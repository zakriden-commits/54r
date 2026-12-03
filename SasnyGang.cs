using System;
using System.Collections.Generic;
using System.IO;
using System.Windows.Forms;
using GTA;
using GTA.Math;
using GTA.Native;

public class SasnyGang : Script
{
    private class MenuItem
    {
        public string Label;
        public Action OnSelect;
        public Func<bool> IsToggle;

        public MenuItem(string label, Action onSelect, Func<bool> isToggle = null)
        {
            Label = label;
            OnSelect = onSelect;
            IsToggle = isToggle;
        }
    }

    // Menu state
    private bool menuOpen = false;
    private int currentMenu = 0; // 0=Main, 1=GangSelect, 2=CustomSkins, 3=Homies, 4=BackupCar, 5=HomieWeapons, 6=Wars, 7=Relations, 8=Emotes
    private int selectedIndex = 0;
    private int scrollOffset = 0;
    private const int MaxVisibleItems = 9;

    // Stability & anti-spam
    private int scriptStartTime = 0;
    private int lastActionTime = 0;
    private const int ActionCooldownMs = 300;
    private Action pendingAction = null;

    // Hint display
    private string hintText = "";
    private int hintExpireTime = 0;

    // Gang settings
    private string currentGangName = "Families";
    private string[] currentGangModels = new[] { "g_m_y_famca_01", "g_m_y_famdnf_01", "g_m_y_famfor_01" };
    private string customCarModel = "greenwood";
    private string customCarName = "Стандартное авто банды";
    private int homieWeaponMode = 2; // 0=Melee, 1=Pistol, 2=SMG, 3=Rifle, 4=Shotgun
    private int homieOrderMode = 0; // 0=Follow, 1=Hold, 2=Attack
    private int relationMode = 1; // 0=War, 1=Normal, 2=Peace
    private int respectPoints = 0;

    // Custom files (shared with Sasny.cs)
    private readonly string customModelsFile = @"scripts\SasnyModels.txt";
    private readonly string customCarsFile = @"scripts\SasnyCars.txt";
    private readonly List<Tuple<string, string>> customModels = new List<Tuple<string, string>>();
    private readonly List<Tuple<string, string>> customCars = new List<Tuple<string, string>>();

    // Entities
    private readonly List<Ped> homies = new List<Ped>();
    private readonly List<Ped> warEnemies = new List<Ped>();
    private readonly List<Vehicle> gangVehicles = new List<Vehicle>();
    private Ped chopDog = null;
    private const int MaxHomies = 12;

    // Relationship groups
    private RelationshipGroup allyGroup;
    private RelationshipGroup rivalGroup;
    private bool groupsInitialized = false;

    // War / Mission state
    private bool warActive = false;
    private bool riotActive = false;
    private int warWave = 0;
    private const int MaxWarWaves = 3;
    private Vector3 warCenter = Vector3.Zero;
    private int lastWarCheck = 0;

    // Features
    private bool crouchEnabled = true;
    private bool isCrouching = false;
    private bool weaponOnBackEnabled = false;
    private Prop backWeaponProp = null;
    private int lastBackWeaponCheck = 0;
    private int lastHomieAiTick = 0;
    private int lastAimRecruitTime = 0;

    private readonly Random rng = new Random();

    public SasnyGang()
    {
        scriptStartTime = Game.GameTime;
        Tick += OnTick;
        KeyDown += OnKeyDown;
        Aborted += OnAborted;
    }

    private void OnAborted(object sender, EventArgs e)
    {
        CleanupBackWeapon();
        CleanupAllHomies();
        StopWarAndRiot(true);
        if (chopDog != null && chopDog.Exists())
        {
            chopDog.Delete();
            chopDog = null;
        }
    }

    private void InitGroups()
    {
        if (groupsInitialized) return;
        try
        {
            allyGroup = World.AddRelationshipGroup("SASNY_GANG_ALLY");
            rivalGroup = World.AddRelationshipGroup("SASNY_GANG_RIVAL");
            ApplyRelationMode();
            groupsInitialized = true;
        }
        catch { }
    }

    private void ApplyRelationMode()
    {
        try
        {
            RelationshipGroup playerGroup = Game.Player.Character.RelationshipGroup;
            allyGroup.SetRelationshipBetweenGroups(playerGroup, Relationship.Companion, true);
            allyGroup.SetRelationshipBetweenGroups(allyGroup, Relationship.Companion, true);

            if (relationMode == 0) // War
            {
                allyGroup.SetRelationshipBetweenGroups(rivalGroup, Relationship.Hate, true);
                playerGroup.SetRelationshipBetweenGroups(rivalGroup, Relationship.Hate, true);
            }
            else if (relationMode == 1) // Normal
            {
                allyGroup.SetRelationshipBetweenGroups(rivalGroup, Relationship.Dislike, true);
                playerGroup.SetRelationshipBetweenGroups(rivalGroup, Relationship.Neutral, true);
            }
            else // Peace
            {
                allyGroup.SetRelationshipBetweenGroups(rivalGroup, Relationship.Like, true);
                playerGroup.SetRelationshipBetweenGroups(rivalGroup, Relationship.Like, true);
            }
        }
        catch { }
    }

    private void ShowHint(string text, int durationMs = 3000)
    {
        hintText = text;
        hintExpireTime = Game.GameTime + durationMs;
    }

    private void OnKeyDown(object sender, KeyEventArgs e)
    {
        if (Game.GameTime - scriptStartTime < 1500) return;

        if (e.KeyCode == Keys.F11)
        {
            menuOpen = !menuOpen;
            if (menuOpen)
            {
                currentMenu = 0;
                selectedIndex = 0;
                scrollOffset = 0;
            }
            return;
        }

        // Crouch toggle on C
        if (e.KeyCode == Keys.C && crouchEnabled && !menuOpen)
        {
            pendingAction = ToggleCrouch;
            return;
        }

        // Aim + E to recruit nearby ped
        if (e.KeyCode == Keys.E && !menuOpen)
        {
            if (Game.GameTime - lastAimRecruitTime > 800)
            {
                pendingAction = TryRecruitAimedPed;
            }
            return;
        }

        if (!menuOpen) return;

        List<MenuItem> items = GetCurrentMenuItems();
        if (items.Count == 0) return;

        if (e.KeyCode == Keys.Up || e.KeyCode == Keys.NumPad8)
        {
            selectedIndex = (selectedIndex - 1 + items.Count) % items.Count;
            UpdateScroll(items.Count);
        }
        else if (e.KeyCode == Keys.Down || e.KeyCode == Keys.NumPad2)
        {
            selectedIndex = (selectedIndex + 1) % items.Count;
            UpdateScroll(items.Count);
        }
        else if (e.KeyCode == Keys.Enter || e.KeyCode == Keys.NumPad5)
        {
            if (Game.GameTime - lastActionTime < ActionCooldownMs) return;
            lastActionTime = Game.GameTime;

            if (selectedIndex >= 0 && selectedIndex < items.Count)
            {
                Action act = items[selectedIndex].OnSelect;
                if (act != null)
                {
                    pendingAction = act;
                }
            }
        }
        else if (e.KeyCode == Keys.Back || e.KeyCode == Keys.NumPad0)
        {
            GoBack();
        }
    }

    private void UpdateScroll(int totalItems)
    {
        if (selectedIndex < scrollOffset)
        {
            scrollOffset = selectedIndex;
        }
        else if (selectedIndex >= scrollOffset + MaxVisibleItems)
        {
            scrollOffset = selectedIndex - MaxVisibleItems + 1;
        }

        if (scrollOffset < 0) scrollOffset = 0;
        if (totalItems <= MaxVisibleItems) scrollOffset = 0;
    }

    private void OpenSubMenu(int menuId)
    {
        currentMenu = menuId;
        selectedIndex = 0;
        scrollOffset = 0;
    }

    private void GoBack()
    {
        if (currentMenu == 0)
        {
            menuOpen = false;
        }
        else if (currentMenu == 2)
        {
            OpenSubMenu(1);
        }
        else if (currentMenu == 4 || currentMenu == 5)
        {
            OpenSubMenu(3);
        }
        else
        {
            OpenSubMenu(0);
        }
    }

    private void OnTick(object sender, EventArgs e)
    {
        if (Game.GameTime - scriptStartTime < 1500) return;

        InitGroups();

        if (pendingAction != null)
        {
            Action act = pendingAction;
            pendingAction = null;
            try
            {
                act();
            }
            catch (Exception ex)
            {
                ShowHint("Ошибка: " + ex.Message, 3000);
            }
        }

        if (Game.GameTime - lastHomieAiTick > 700)
        {
            lastHomieAiTick = Game.GameTime;
            UpdateHomiesAndChop();
        }

        if ((warActive || riotActive) && Game.GameTime - lastWarCheck > 800)
        {
            lastWarCheck = Game.GameTime;
            UpdateWarAndRiot();
        }

        if (weaponOnBackEnabled && Game.GameTime - lastBackWeaponCheck > 400)
        {
            lastBackWeaponCheck = Game.GameTime;
            UpdateWeaponOnBack();
        }

        if (menuOpen)
        {
            DisableMenuControls();
            DrawMenu();
        }

        if (warActive || riotActive)
        {
            DrawWarHud();
        }

        if (!string.IsNullOrEmpty(hintText) && Game.GameTime < hintExpireTime)
        {
            DrawHint(hintText);
        }
    }

    private void DisableMenuControls()
    {
        Game.DisableControlThisFrame(GTA.Control.Phone);
        Game.DisableControlThisFrame(GTA.Control.PhoneUp);
        Game.DisableControlThisFrame(GTA.Control.PhoneDown);
        Game.DisableControlThisFrame(GTA.Control.PhoneSelect);
        Game.DisableControlThisFrame(GTA.Control.PhoneCancel);
    }

    private List<MenuItem> GetCurrentMenuItems()
    {
        var items = new List<MenuItem>();

        if (currentMenu == 0) // Main
        {
            items.Add(new MenuItem("Выбор банды (" + currentGangName + ")  >", () => OpenSubMenu(1)));
            items.Add(new MenuItem("Братки и подкрепление (" + CountAliveHomies() + "/" + MaxHomies + ")  >", () => OpenSubMenu(3)));
            items.Add(new MenuItem("Войны банд и миссии  >", () => OpenSubMenu(6)));
            items.Add(new MenuItem("Отношения банд  >", () => OpenSubMenu(7)));
            items.Add(new MenuItem("Эмоции, Чоп и фишки  >", () => OpenSubMenu(8)));
            items.Add(new MenuItem("Уважение (Respect): " + respectPoints, () =>
            {
                ShowHint("Уважение: " + respectPoints + ". Побеждай в войнах банд!", 3000);
            }));
        }
        else if (currentMenu == 1) // Gang Select
        {
            items.Add(new MenuItem("Families (Зелёные)", () =>
            {
                currentGangName = "Families";
                currentGangModels = new[] { "g_m_y_famca_01", "g_m_y_famdnf_01", "g_m_y_famfor_01" };
                customCarModel = "greenwood";
                customCarName = "Greenwood (Families)";
                ShowHint("Выбрана банда: Families", 3000);
            }));
            items.Add(new MenuItem("Ballas (Фиолетовые)", () =>
            {
                currentGangName = "Ballas";
                currentGangModels = new[] { "g_m_y_ballaeast_01", "g_m_y_ballaorig_01", "g_m_y_ballasout_01" };
                customCarModel = "buccaneer2";
                customCarName = "Buccaneer (Ballas)";
                ShowHint("Выбрана банда: Ballas", 3000);
            }));
            items.Add(new MenuItem("Vagos (Жёлтые)", () =>
            {
                currentGangName = "Vagos";
                currentGangModels = new[] { "g_m_y_mexgoon_01", "g_m_y_mexgoon_02", "g_m_y_mexgoon_03" };
                customCarModel = "chino2";
                customCarName = "Chino (Vagos)";
                ShowHint("Выбрана банда: Vagos", 3000);
            }));
            items.Add(new MenuItem("Своя банда (из SasnyModels.txt)  >", () =>
            {
                LoadCustomModels();
                OpenSubMenu(2);
            }));
        }
        else if (currentMenu == 2) // Custom Skins for Gang
        {
            items.Add(new MenuItem("Обновить список (SasnyModels.txt)", () =>
            {
                LoadCustomModels();
                ShowHint("Найдено скинов: " + customModels.Count, 3000);
            }));

            if (customModels.Count > 0)
            {
                items.Add(new MenuItem("Использовать ВСЕ скины случайно", () =>
                {
                    var list = new List<string>();
                    foreach (var m in customModels) list.Add(m.Item2);
                    currentGangModels = list.ToArray();
                    currentGangName = "Своя банда (Микс)";
                    ShowHint("Банда использует все скины из SasnyModels.txt!", 3000);
                }));
            }

            foreach (var entry in customModels)
            {
                string disp = entry.Item1;
                string modelName = entry.Item2;
                items.Add(new MenuItem("Скин банды: " + disp, () =>
                {
                    currentGangModels = new[] { modelName };
                    currentGangName = disp;
                    ShowHint("Скин банды установлен: " + disp, 3000);
                }));
            }
        }
        else if (currentMenu == 3) // Homies & Backup
        {
            items.Add(new MenuItem("Заспавнить братка (+1)", () => SpawnHomies(1)));
            items.Add(new MenuItem("Заспавнить отряд (+4)", () => SpawnHomies(4)));
            items.Add(new MenuItem("Вызвать подкрепление на авто", CallVehicleBackup));
            items.Add(new MenuItem("Авто подкрепления (" + customCarName + ")  >", () =>
            {
                LoadCustomCars();
                OpenSubMenu(4);
            }));
            items.Add(new MenuItem("Оружие братков (" + GetWeaponModeName() + ")  >", () => OpenSubMenu(5)));
            items.Add(new MenuItem("Приказ: " + GetOrderModeName(), CycleOrderMode));
            items.Add(new MenuItem("Убрать всех братков", () =>
            {
                CleanupAllHomies();
                ShowHint("Все братки распущены.", 2500);
            }));
        }
        else if (currentMenu == 4) // Backup Car
        {
            items.Add(new MenuItem("Обновить список (SasnyCars.txt)", () =>
            {
                LoadCustomCars();
                ShowHint("Найдено скачанных авто: " + customCars.Count, 3000);
            }));
            items.Add(new MenuItem("Стандартное авто (Kuruma)", () =>
            {
                customCarModel = "kuruma";
                customCarName = "Kuruma";
                ShowHint("Авто подкрепления: Kuruma", 2500);
            }));
            items.Add(new MenuItem("Джип банды (Granger)", () =>
            {
                customCarModel = "granger";
                customCarName = "Granger";
                ShowHint("Авто подкрепления: Granger", 2500);
            }));
            items.Add(new MenuItem("Мафия-седан (Schafter)", () =>
            {
                customCarModel = "schafter2";
                customCarName = "Schafter";
                ShowHint("Авто подкрепления: Schafter", 2500);
            }));

            foreach (var car in customCars)
            {
                string cName = car.Item1;
                string cModel = car.Item2;
                items.Add(new MenuItem("[Скачано] " + cName, () =>
                {
                    customCarModel = cModel;
                    customCarName = cName;
                    ShowHint("Авто подкрепления: " + cName, 2500);
                }));
            }
        }
        else if (currentMenu == 5) // Homie Weapons
        {
            items.Add(new MenuItem("Кулаки и биты", () => SetHomieWeaponMode(0)));
            items.Add(new MenuItem("Пистолеты", () => SetHomieWeaponMode(1)));
            items.Add(new MenuItem("Узи / Микро-ПП", () => SetHomieWeaponMode(2)));
            items.Add(new MenuItem("Автоматы (AK / Carbine)", () => SetHomieWeaponMode(3)));
            items.Add(new MenuItem("Дробовики", () => SetHomieWeaponMode(4)));
        }
        else if (currentMenu == 6) // Wars & Missions
        {
            items.Add(new MenuItem("Захват района (Война банд)", StartGangWar));
            items.Add(new MenuItem("Бунт против копов (Riot)", StartPoliceRiot));
            items.Add(new MenuItem("Остановить войну / бунт", () => StopWarAndRiot(false)));
        }
        else if (currentMenu == 7) // Relations
        {
            items.Add(new MenuItem("Война (враги атакуют сразу)", () =>
            {
                relationMode = 0;
                ApplyRelationMode();
                ShowHint("Отношения: ВОЙНА", 2500);
            }, () => relationMode == 0));
            items.Add(new MenuItem("Обычно (стандарт)", () =>
            {
                relationMode = 1;
                ApplyRelationMode();
                ShowHint("Отношения: ОБЫЧНО", 2500);
            }, () => relationMode == 1));
            items.Add(new MenuItem("Мир (никто не трогает)", () =>
            {
                relationMode = 2;
                ApplyRelationMode();
                ShowHint("Отношения: МИР", 2500);
            }, () => relationMode == 2));
        }
        else if (currentMenu == 8) // Emotes & Extras
        {
            items.Add(new MenuItem("Чоп (собака-защитник)", ToggleChop, () => chopDog != null && chopDog.Exists() && chopDog.IsAlive));
            items.Add(new MenuItem("Приседание на [C]", () =>
            {
                crouchEnabled = !crouchEnabled;
                if (!crouchEnabled && isCrouching) ToggleCrouch();
                ShowHint("Приседание на [C]: " + (crouchEnabled ? "ВКЛ" : "ВЫКЛ"), 2500);
            }, () => crouchEnabled));
            items.Add(new MenuItem("Автомат за спиной", () =>
            {
                weaponOnBackEnabled = !weaponOnBackEnabled;
                if (!weaponOnBackEnabled) CleanupBackWeapon();
                ShowHint("Автомат за спиной: " + (weaponOnBackEnabled ? "ВКЛ" : "ВЫКЛ"), 2500);
            }, () => weaponOnBackEnabled));
            items.Add(new MenuItem("Эмоция: Курить", () => PlayEmote("WORLD_HUMAN_SMOKING", "Курить")));
            items.Add(new MenuItem("Эмоция: Пить", () => PlayEmote("WORLD_HUMAN_DRINKING", "Пить")));
            items.Add(new MenuItem("Эмоция: Отдыхать / Сидеть", () => PlayEmote("WORLD_HUMAN_PICNIC", "Отдыхать")));
            items.Add(new MenuItem("Эмоция: Сложить руки", () => PlayEmote("WORLD_HUMAN_STAND_IMPATIENT", "Сложить руки")));
            items.Add(new MenuItem("Сбросить эмоцию", () =>
            {
                Game.Player.Character.Task.ClearAllImmediately();
                ShowHint("Эмоция сброшена", 2000);
            }));
        }

        return items;
    }

    private string GetCurrentMenuTitle()
    {
        switch (currentMenu)
        {
            case 1: return "ВЫБОР БАНДЫ";
            case 2: return "СКИНЫ ИЗ SASNYMODELS";
            case 3: return "БРАТКИ И ПОДКРЕПЛЕНИЕ";
            case 4: return "АВТО ПОДКРЕПЛЕНИЯ";
            case 5: return "ОРУЖИЕ БРАТКОВ";
            case 6: return "ВОЙНЫ И МИССИИ";
            case 7: return "ОТНОШЕНИЯ БАНД";
            case 8: return "ЭМОЦИИ И ФИШКИ";
            default: return "ГЛАВНОЕ МЕНЮ";
        }
    }

    // ==================== CUSTOM LISTS ====================

    private void LoadCustomModels()
    {
        customModels.Clear();
        try
        {
            if (!File.Exists(customModelsFile)) return;
            foreach (string rawLine in File.ReadAllLines(customModelsFile))
            {
                string line = rawLine.Trim();
                if (string.IsNullOrEmpty(line) || line.StartsWith("#") || line.StartsWith("//")) continue;
                int eq = line.IndexOf('=');
                if (eq > 0)
                {
                    string name = line.Substring(0, eq).Trim();
                    string model = line.Substring(eq + 1).Trim();
                    if (!string.IsNullOrEmpty(model)) customModels.Add(new Tuple<string, string>(name, model));
                }
                else
                {
                    customModels.Add(new Tuple<string, string>(line, line));
                }
            }
        }
        catch { }
    }

    private void LoadCustomCars()
    {
        customCars.Clear();
        try
        {
            if (!File.Exists(customCarsFile)) return;
            foreach (string rawLine in File.ReadAllLines(customCarsFile))
            {
                string line = rawLine.Trim();
                if (string.IsNullOrEmpty(line) || line.StartsWith("#") || line.StartsWith("//")) continue;
                int eq = line.IndexOf('=');
                if (eq > 0)
                {
                    string name = line.Substring(0, eq).Trim();
                    string model = line.Substring(eq + 1).Trim();
                    if (!string.IsNullOrEmpty(model)) customCars.Add(new Tuple<string, string>(name, model));
                }
                else
                {
                    customCars.Add(new Tuple<string, string>(line, line));
                }
            }
        }
        catch { }
    }

    // ==================== HOMIES & BACKUP ====================

    private int CountAliveHomies()
    {
        int c = 0;
        for (int i = homies.Count - 1; i >= 0; i--)
        {
            if (homies[i] != null && homies[i].Exists() && homies[i].IsAlive) c++;
        }
        return c;
    }

    private string GetWeaponModeName()
    {
        switch (homieWeaponMode)
        {
            case 0: return "Кулаки/Биты";
            case 1: return "Пистолеты";
            case 2: return "Узи/ПП";
            case 3: return "Автоматы";
            case 4: return "Дробовики";
            default: return "Узи/ПП";
        }
    }

    private string GetOrderModeName()
    {
        switch (homieOrderMode)
        {
            case 0: return "Следовать";
            case 1: return "Держать позицию";
            case 2: return "В атаку!";
            default: return "Следовать";
        }
    }

    private void SetHomieWeaponMode(int mode)
    {
        homieWeaponMode = mode;
        foreach (Ped p in homies)
        {
            if (p != null && p.Exists() && p.IsAlive)
            {
                EquipHomieWeapon(p);
            }
        }
        ShowHint("Оружие братков: " + GetWeaponModeName(), 2500);
    }

    private void EquipHomieWeapon(Ped p)
    {
        p.Weapons.RemoveAll();
        switch (homieWeaponMode)
        {
            case 0:
                p.Weapons.Give(WeaponHash.Bat, 1, true, true);
                break;
            case 1:
                p.Weapons.Give(WeaponHash.Pistol, 250, true, true);
                break;
            case 2:
                p.Weapons.Give(WeaponHash.MicroSMG, 400, true, true);
                break;
            case 3:
                p.Weapons.Give(WeaponHash.AssaultRifle, 500, true, true);
                break;
            case 4:
                p.Weapons.Give(WeaponHash.PumpShotgun, 120, true, true);
                break;
        }
    }

    private void CycleOrderMode()
    {
        homieOrderMode = (homieOrderMode + 1) % 3;
        ShowHint("Приказ браткам: " + GetOrderModeName(), 2500);
    }

    private void ConfigureHomie(Ped p)
    {
        p.RelationshipGroup = allyGroup;
        p.MaxHealth = 500;
        p.Health = 500;
        p.Armor = 100;
        p.Accuracy = 75;
        p.CanSufferCriticalHits = false;
        Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, p.Handle, 46, true); // Always fight
        Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, p.Handle, 5, true);  // Fight armed
        Function.Call(Hash.SET_PED_FLEE_ATTRIBUTES, p.Handle, 0, false);   // Never flee
        EquipHomieWeapon(p);

        Blip b = p.AddBlip();
        if (b != null)
        {
            b.Color = BlipColor.Green;
            b.Scale = 0.65f;
        }
    }

    private void SpawnHomies(int count)
    {
        int alive = CountAliveHomies();
        if (alive >= MaxHomies)
        {
            ShowHint("Максимум братков (" + MaxHomies + ") уже на месте!", 3000);
            return;
        }

        int toSpawn = Math.Min(count, MaxHomies - alive);
        Ped player = Game.Player.Character;
        int spawned = 0;

        for (int i = 0; i < toSpawn; i++)
        {
            string modelName = currentGangModels[rng.Next(currentGangModels.Length)];
            Model m = new Model(modelName);
            m.Request(2000);
            if (!m.IsLoaded) continue;

            float angle = (float)(rng.NextDouble() * Math.PI * 2.0);
            float dist = 3.0f + (float)rng.NextDouble() * 3.0f;
            Vector3 pos = player.Position + new Vector3((float)Math.Cos(angle) * dist, (float)Math.Sin(angle) * dist, 0.5f);

            Ped p = World.CreatePed(m, pos);
            if (p != null)
            {
                ConfigureHomie(p);
                homies.Add(p);
                spawned++;
            }
            m.MarkAsNoLongerNeeded();
        }

        if (spawned > 0)
            ShowHint("Прибыло братков: " + spawned + " (" + currentGangName + ")", 3000);
        else
            ShowHint("Не удалось загрузить модель банды!", 3000);
    }

    private void CallVehicleBackup()
    {
        if (CountAliveHomies() >= MaxHomies)
        {
            ShowHint("Максимум братков уже на месте!", 3000);
            return;
        }

        Ped player = Game.Player.Character;
        Model carModel = new Model(customCarModel);
        carModel.Request(2500);
        if (!carModel.IsLoaded)
        {
            carModel = new Model("kuruma");
            carModel.Request(2000);
        }
        if (!carModel.IsLoaded)
        {
            ShowHint("Не удалось загрузить авто подкрепления!", 3000);
            return;
        }

        Vector3 spawnPos = World.GetNextPositionOnStreet(player.Position + player.ForwardVector * 25f);
        Vehicle veh = World.CreateVehicle(carModel, spawnPos);
        carModel.MarkAsNoLongerNeeded();

        if (veh == null) return;
        veh.PlaceOnGround();
        gangVehicles.Add(veh);

        VehicleSeat[] seats = { VehicleSeat.Driver, VehicleSeat.Passenger, VehicleSeat.LeftRear };
        Ped driver = null;
        int spawned = 0;

        for (int i = 0; i < seats.Length && CountAliveHomies() < MaxHomies; i++)
        {
            string modelName = currentGangModels[rng.Next(currentGangModels.Length)];
            Model pm = new Model(modelName);
            pm.Request(2000);
            if (!pm.IsLoaded) continue;

            Ped p = veh.CreatePedOnSeat(seats[i], pm);
            pm.MarkAsNoLongerNeeded();

            if (p != null)
            {
                ConfigureHomie(p);
                homies.Add(p);
                if (i == 0) driver = p;
                spawned++;
            }
        }

        if (driver != null)
        {
            Function.Call(Hash.TASK_VEHICLE_DRIVE_TO_COORD, driver.Handle, veh.Handle,
                player.Position.X, player.Position.Y, player.Position.Z,
                35.0f, 0, veh.Model.Hash, 786603, 8.0f, true);
        }

        ShowHint("Подкрепление на " + customCarName + " в пути! (+" + spawned + ")", 3500);
    }

    private void TryRecruitAimedPed()
    {
        Ped player = Game.Player.Character;
        Entity aimed = Game.Player.TargetedEntity;
        if (aimed == null || !(aimed is Ped)) return;

        Ped target = (Ped)aimed;
        if (!target.Exists() || !target.IsAlive || target == player || homies.Contains(target)) return;
        if (target.Position.DistanceTo(player.Position) > 18f) return;

        if (CountAliveHomies() >= MaxHomies)
        {
            ShowHint("Максимум братков (" + MaxHomies + ")!", 2500);
            return;
        }

        lastAimRecruitTime = Game.GameTime;
        ConfigureHomie(target);
        homies.Add(target);
        ShowHint("Новый браток принят в банду!", 2500);
    }

    private void UpdateHomiesAndChop()
    {
        Ped player = Game.Player.Character;

        for (int i = homies.Count - 1; i >= 0; i--)
        {
            Ped p = homies[i];
            if (p == null || !p.Exists() || p.IsDead)
            {
                if (p != null && p.Exists())
                {
                    if (p.AttachedBlip != null && p.AttachedBlip.Exists()) p.AttachedBlip.Delete();
                    p.MarkAsNoLongerNeeded();
                }
                homies.RemoveAt(i);
                continue;
            }

            float dist = p.Position.DistanceTo(player.Position);

            // Exit backup car when close to player
            if (p.IsInVehicle() && !player.IsInVehicle() && dist < 16f)
            {
                p.Task.LeaveVehicle();
                continue;
            }

            // Teleport closer if way too far while following
            if (homieOrderMode == 0 && dist > 95f && !p.IsInCombat)
            {
                p.Position = player.Position - player.ForwardVector * 5f + new Vector3(0f, 0f, 0.5f);
                continue;
            }

            if (p.IsInCombat) continue;

            if (homieOrderMode == 0) // Follow
            {
                if (player.IsInVehicle() && !p.IsInVehicle() && dist < 20f)
                {
                    Vehicle pv = player.CurrentVehicle;
                    if (pv != null && (pv.IsSeatFree(VehicleSeat.Passenger) || pv.IsSeatFree(VehicleSeat.LeftRear) || pv.IsSeatFree(VehicleSeat.RightRear)))
                    {
                        p.Task.EnterVehicle(pv, VehicleSeat.Any, 5000, 2.0f);
                        continue;
                    }
                }
                if (dist > 8f)
                {
                    p.Task.RunTo(player.Position);
                }
            }
            else if (homieOrderMode == 1) // Hold
            {
                p.Task.GuardCurrentPosition();
            }
            else if (homieOrderMode == 2) // Attack
            {
                p.Task.CombatHatedTargetsAroundPed(60f);
            }
        }

        // Update Chop
        if (chopDog != null)
        {
            if (!chopDog.Exists() || chopDog.IsDead)
            {
                if (chopDog.Exists()) chopDog.MarkAsNoLongerNeeded();
                chopDog = null;
            }
            else
            {
                float d = chopDog.Position.DistanceTo(player.Position);
                if (d > 60f)
                {
                    chopDog.Position = player.Position + player.RightVector * 2f;
                }
                else if (d > 6f && !chopDog.IsInCombat)
                {
                    chopDog.Task.RunTo(player.Position);
                }
            }
        }
    }

    private void CleanupAllHomies()
    {
        foreach (Ped p in homies)
        {
            if (p != null && p.Exists())
            {
                if (p.AttachedBlip != null && p.AttachedBlip.Exists()) p.AttachedBlip.Delete();
                p.Delete();
            }
        }
        homies.Clear();

        foreach (Vehicle v in gangVehicles)
        {
            if (v != null && v.Exists()) v.MarkAsNoLongerNeeded();
        }
        gangVehicles.Clear();
    }

    // ==================== WARS & RIOT ====================

    private void StartGangWar()
    {
        if (warActive || riotActive)
        {
            ShowHint("Сначала заверши текущую войну/бунт!", 3000);
            return;
        }

        warActive = true;
        warWave = 1;
        warCenter = Game.Player.Character.Position;
        relationMode = 0;
        ApplyRelationMode();
        SpawnWarWave(warWave);
        ShowHint("ВОЙНА БАНД НАЧАЛАСЬ! Волна 1/" + MaxWarWaves, 4000);
    }

    private void SpawnWarWave(int wave)
    {
        string[] rivalModels = currentGangName == "Ballas"
            ? new[] { "g_m_y_famca_01", "g_m_y_famdnf_01", "g_m_y_mexgoon_01" }
            : new[] { "g_m_y_ballaeast_01", "g_m_y_ballaorig_01", "g_m_y_mexgoon_02" };

        int count = 4 + wave * 2;
        WeaponHash weapon = wave == 1 ? WeaponHash.Pistol : (wave == 2 ? WeaponHash.MicroSMG : WeaponHash.AssaultRifle);

        for (int i = 0; i < count; i++)
        {
            Model m = new Model(rivalModels[rng.Next(rivalModels.Length)]);
            m.Request(2000);
            if (!m.IsLoaded) continue;

            float angle = (float)(rng.NextDouble() * Math.PI * 2.0);
            float dist = 25f + (float)rng.NextDouble() * 15f;
            Vector3 pos = warCenter + new Vector3((float)Math.Cos(angle) * dist, (float)Math.Sin(angle) * dist, 1.0f);
            pos = World.GetNextPositionOnSidewalk(pos);

            Ped enemy = World.CreatePed(m, pos);
            m.MarkAsNoLongerNeeded();

            if (enemy != null)
            {
                enemy.RelationshipGroup = rivalGroup;
                enemy.MaxHealth = 250;
                enemy.Health = 250;
                enemy.Weapons.Give(weapon, 300, true, true);
                Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, enemy.Handle, 46, true);
                Function.Call(Hash.SET_PED_FLEE_ATTRIBUTES, enemy.Handle, 0, false);
                enemy.Task.Combat(Game.Player.Character);

                Blip b = enemy.AddBlip();
                if (b != null)
                {
                    b.Color = BlipColor.Red;
                    b.Scale = 0.7f;
                }
                warEnemies.Add(enemy);
            }
        }
    }

    private void StartPoliceRiot()
    {
        if (warActive || riotActive)
        {
            ShowHint("Сначала заверши текущую войну/бунт!", 3000);
            return;
        }

        riotActive = true;
        Game.Player.WantedLevel = 3;
        SpawnHomies(4);
        homieOrderMode = 2; // Attack
        ShowHint("БУНТ ПРОТИВ КОПОВ НАЧАЛСЯ! Держитесь!", 4000);
    }

    private void UpdateWarAndRiot()
    {
        if (warActive)
        {
            int alive = 0;
            for (int i = warEnemies.Count - 1; i >= 0; i--)
            {
                Ped e = warEnemies[i];
                if (e == null || !e.Exists() || e.IsDead)
                {
                    if (e != null && e.Exists())
                    {
                        if (e.AttachedBlip != null && e.AttachedBlip.Exists()) e.AttachedBlip.Delete();
                        e.MarkAsNoLongerNeeded();
                    }
                    warEnemies.RemoveAt(i);
                    respectPoints += 10;
                }
                else
                {
                    alive++;
                }
            }

            if (alive == 0)
            {
                if (warWave < MaxWarWaves)
                {
                    warWave++;
                    SpawnWarWave(warWave);
                    ShowHint("Волна " + warWave + "/" + MaxWarWaves + "! Враги наступают!", 3500);
                }
                else
                {
                    warActive = false;
                    respectPoints += 100;
                    Game.Player.Money += 15000;
                    ShowHint("РАЙОН ЗАХВАЧЕН! +100 Уважения и +$15,000!", 5000);
                }
            }
        }

        if (riotActive && Game.Player.WantedLevel == 0)
        {
            riotActive = false;
            respectPoints += 150;
            ShowHint("ВЫ ПЕРЕЖИЛИ БУНТ! +150 Уважения!", 4500);
        }
    }

    private void StopWarAndRiot(bool silent)
    {
        warActive = false;
        riotActive = false;
        foreach (Ped e in warEnemies)
        {
            if (e != null && e.Exists())
            {
                if (e.AttachedBlip != null && e.AttachedBlip.Exists()) e.AttachedBlip.Delete();
                e.Delete();
            }
        }
        warEnemies.Clear();
        if (!silent) ShowHint("Война / бунт остановлены.", 2500);
    }

    // ==================== EMOTES, CHOP, CROUCH, WEAPON ON BACK ====================

    private void ToggleChop()
    {
        if (chopDog != null && chopDog.Exists())
        {
            if (chopDog.AttachedBlip != null && chopDog.AttachedBlip.Exists()) chopDog.AttachedBlip.Delete();
            chopDog.Delete();
            chopDog = null;
            ShowHint("Чоп отправлен домой.", 2500);
            return;
        }

        Model m = new Model("a_c_chop");
        m.Request(2000);
        if (!m.IsLoaded)
        {
            ShowHint("Не удалось заспавнить Чопа!", 2500);
            return;
        }

        Ped player = Game.Player.Character;
        chopDog = World.CreatePed(m, player.Position + player.RightVector * 2.0f);
        m.MarkAsNoLongerNeeded();

        if (chopDog != null)
        {
            chopDog.RelationshipGroup = allyGroup;
            chopDog.MaxHealth = 400;
            chopDog.Health = 400;
            Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, chopDog.Handle, 46, true);
            Blip b = chopDog.AddBlip();
            if (b != null)
            {
                b.Color = BlipColor.Yellow;
                b.Scale = 0.65f;
            }
            ShowHint("Чоп рядом и готов защищать!", 2500);
        }
    }

    private void ToggleCrouch()
    {
        Ped player = Game.Player.Character;
        if (player.IsInVehicle()) return;

        isCrouching = !isCrouching;
        if (isCrouching)
        {
            Function.Call(Hash.REQUEST_CLIP_SET, "move_ped_crouched");
            int wait = 0;
            while (!Function.Call<bool>(Hash.HAS_CLIP_SET_LOADED, "move_ped_crouched") && wait < 20)
            {
                Script.Wait(10);
                wait++;
            }
            Function.Call(Hash.SET_PED_MOVEMENT_CLIPSET, player.Handle, "move_ped_crouched", 0.25f);
        }
        else
        {
            Function.Call(Hash.RESET_PED_MOVEMENT_CLIPSET, player.Handle, 0.25f);
        }
    }

    private void UpdateWeaponOnBack()
    {
        Ped player = Game.Player.Character;
        if (!player.Exists() || player.IsDead)
        {
            CleanupBackWeapon();
            return;
        }

        WeaponHash current = player.Weapons.Current.Hash;
        bool holdingUnarmed = (current == WeaponHash.Unarmed);

        if (holdingUnarmed)
        {
            if (backWeaponProp == null || !backWeaponProp.Exists())
            {
                Model m = new Model("w_ar_assaultrifle");
                m.Request(500);
                if (m.IsLoaded)
                {
                    backWeaponProp = World.CreateProp(m, player.Position, false, false);
                    m.MarkAsNoLongerNeeded();
                    if (backWeaponProp != null && backWeaponProp.Exists())
                    {
                        backWeaponProp.IsCollisionEnabled = false;
                        int boneIndex = Function.Call<int>(Hash.GET_PED_BONE_INDEX, player.Handle, 24818); // SKEL_Spine3
                        Function.Call(Hash.ATTACH_ENTITY_TO_ENTITY,
                            backWeaponProp.Handle, player.Handle, boneIndex,
                            0.075f, -0.15f, -0.02f,
                            0.0f, 165.0f, 0.0f,
                            true, true, false, true, 2, true);
                    }
                }
            }
        }
        else
        {
            CleanupBackWeapon();
        }
    }

    private void CleanupBackWeapon()
    {
        if (backWeaponProp != null && backWeaponProp.Exists())
        {
            backWeaponProp.Delete();
        }
        backWeaponProp = null;
    }

    private void PlayEmote(string scenario, string label)
    {
        Ped player = Game.Player.Character;
        if (player.IsInVehicle())
        {
            ShowHint("Выйди из машины для эмоции!", 2500);
            return;
        }
        player.Task.ClearAllImmediately();
        Function.Call(Hash.TASK_START_SCENARIO_IN_PLACE, player.Handle, scenario, 0, true);
        ShowHint("Эмоция: " + label, 2500);
    }

    // ==================== DRAWING ====================

    private void DrawMenu()
    {
        List<MenuItem> items = GetCurrentMenuItems();
        int visibleCount = Math.Min(items.Count, MaxVisibleItems);

        float x = 0.02f;
        float y = 0.03f;
        float width = 0.23f;
        float headerH = 0.045f;
        float subH = 0.026f;
        float itemH = 0.031f;

        // Header
        DrawRect(x + width / 2f, y + headerH / 2f, width, headerH, 20, 20, 28, 230);
        int pulse = (int)(180 + 75 * Math.Sin(Game.GameTime * 0.008));
        DrawText("SASNY GANG V1.0", x + width / 2f, y + 0.008f, 0.52f, pulse, 255, 120, 255, true, 1);

        // Subtitle
        float curY = y + headerH;
        DrawRect(x + width / 2f, curY + subH / 2f, width, subH, 10, 10, 14, 220);
        DrawText(GetCurrentMenuTitle() + " (" + (selectedIndex + 1) + "/" + items.Count + ")", x + 0.007f, curY + 0.003f, 0.28f, 180, 255, 180, 255, false, 0);
        curY += subH;

        // Items
        for (int i = 0; i < visibleCount; i++)
        {
            int idx = scrollOffset + i;
            if (idx >= items.Count) break;
            MenuItem item = items[idx];
            bool sel = (idx == selectedIndex);

            if (sel)
                DrawRect(x + width / 2f, curY + itemH / 2f, width, itemH, 45, 130, 65, 225);
            else
                DrawRect(x + width / 2f, curY + itemH / 2f, width, itemH, 18, 18, 22, 195);

            DrawText(item.Label, x + 0.007f, curY + 0.004f, 0.30f, sel ? 255 : 225, 255, sel ? 255 : 225, 255, false, 0);

            if (item.IsToggle != null)
            {
                bool on = item.IsToggle();
                int r = on ? 60 : 230;
                int g = on ? 235 : 60;
                int b = 60;
                DrawText("●", x + width - 0.015f, curY + 0.002f, 0.34f, r, g, b, 255, false, 0);
            }

            curY += itemH;
        }

        // Footer
        DrawRect(x + width / 2f, curY + 0.012f, width, 0.024f, 10, 10, 14, 215);
        DrawText("F11: Меню | Прицел+E: Нанять | C: Присесть", x + 0.007f, curY + 0.003f, 0.24f, 180, 180, 190, 255, false, 0);
    }

    private void DrawWarHud()
    {
        string hud = warActive
            ? "ВОЙНА БАНД | Волна: " + warWave + "/" + MaxWarWaves + " | Врагов: " + warEnemies.Count + " | Уважение: " + respectPoints
            : "БУНТ ПРОТИВ КОПОВ | Розыск: " + Game.Player.WantedLevel + "★ | Уважение: " + respectPoints;

        DrawRect(0.5f, 0.04f, 0.42f, 0.032f, 15, 15, 20, 200);
        DrawText(hud, 0.5f, 0.027f, 0.32f, 255, 210, 80, 255, true, 0);
    }

    private void DrawHint(string text)
    {
        DrawRect(0.5f, 0.92f, 0.46f, 0.036f, 15, 15, 20, 210);
        DrawText(text, 0.5f, 0.906f, 0.33f, 160, 255, 160, 255, true, 0);
    }

    private void DrawRect(float x, float y, float w, float h, int r, int g, int b, int a)
    {
        Function.Call(Hash.DRAW_RECT, x, y, w, h, r, g, b, a);
    }

    private void DrawText(string text, float x, float y, float scale, int r, int g, int b, int a, bool center, int font)
    {
        Function.Call(Hash.SET_TEXT_FONT, font);
        Function.Call(Hash.SET_TEXT_SCALE, scale, scale);
        Function.Call(Hash.SET_TEXT_COLOUR, r, g, b, a);
        Function.Call(Hash.SET_TEXT_CENTRE, center);
        Function.Call(Hash.SET_TEXT_OUTLINE);
        Function.Call(Hash.BEGIN_TEXT_COMMAND_DISPLAY_TEXT, "STRING");
        Function.Call(Hash.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME, text);
        Function.Call(Hash.END_TEXT_COMMAND_DISPLAY_TEXT, x, y);
    }
}
