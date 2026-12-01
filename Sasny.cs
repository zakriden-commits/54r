using System;
using System.Collections.Generic;
using System.Drawing;
using System.Windows.Forms;
using GTA;
using GTA.Math;
using GTA.Native;

public class SasnyTrainer : Script
{
    // --- Состояние меню ---
    private bool menuOpen = false;
    private int currentMenu = 0; // 0 = Главное, 1 = Игрок, 2 = Оружие, 3 = Машины, 4 = Выбор авто, 5 = Цвет авто
    private int selectedIndex = 0;
    private int scrollOffset = 0;
    private const int MaxVisibleItems = 10;

    // --- Подсказка в правом верхнем углу ---
    private string hintText = "";
    private int hintEndTime = 0;

    // --- Функции: Игрок ---
    private bool godMode = false;
    private bool superJump = false;
    private bool fastRun = false;
    private bool neverWanted = false;
    private bool flyMode = false;
    private bool ragdollMode = false;
    private bool wasJumping = false;

    // --- Функции: Оружие ---
    private bool fireAmmo = false;
    private bool explosiveAmmo = false;

    // --- Функции: Машины ---
    private bool carFly = false;
    private bool carGodMode = false;
    private bool rainbowCar = false;
    private float rainbowHue = 0f;

    // --- Список машин для спавна (GTA V Legacy) ---
    private readonly List<Tuple<string, VehicleHash>> vehicleList = new List<Tuple<string, VehicleHash>>
    {
        Tuple.Create("Adder (Суперкар)", VehicleHash.Adder),
        Tuple.Create("Zentorno (Суперкар)", VehicleHash.Zentorno),
        Tuple.Create("T20 (Суперкар)", VehicleHash.T20),
        Tuple.Create("Osiris (Суперкар)", VehicleHash.Osiris),
        Tuple.Create("Entity XF (Суперкар)", VehicleHash.EntityXF),
        Tuple.Create("Turismo R (Суперкар)", VehicleHash.TurismoR),
        Tuple.Create("Infernus (Суперкар)", VehicleHash.Infernus),
        Tuple.Create("Bullet (Суперкар)", VehicleHash.Bullet),
        Tuple.Create("Cheetah (Суперкар)", VehicleHash.Cheetah),
        Tuple.Create("Kuruma Броня (Спорт)", VehicleHash.Kuruma2),
        Tuple.Create("Elegy RH8 (Спорт)", VehicleHash.Elegy2),
        Tuple.Create("Sultan (Спорт)", VehicleHash.Sultan),
        Tuple.Create("Comet (Спорт)", VehicleHash.Comet2),
        Tuple.Create("Jester (Спорт)", VehicleHash.Jester),
        Tuple.Create("Massacro (Спорт)", VehicleHash.Massacro),
        Tuple.Create("Banshee (Спорт)", VehicleHash.Banshee),
        Tuple.Create("Feltzer (Спорт)", VehicleHash.Feltzer2),
        Tuple.Create("Dominator (Маслкар)", VehicleHash.Dominator),
        Tuple.Create("Sabre Turbo (Маслкар)", VehicleHash.SabreGT),
        Tuple.Create("Duke O'Death (Броня)", VehicleHash.Dukes2),
        Tuple.Create("Insurgent (Внедорожник)", VehicleHash.Insurgent2),
        Tuple.Create("Sandking XL (Внедорожник)", VehicleHash.Sandking),
        Tuple.Create("Dubsta 6x6 (Внедорожник)", VehicleHash.Dubsta3),
        Tuple.Create("Bati 801 (Мотоцикл)", VehicleHash.Bati),
        Tuple.Create("Hakuchou (Мотоцикл)", VehicleHash.Hakuchou),
        Tuple.Create("Sanchez (Кроссовый)", VehicleHash.Sanchez),
        Tuple.Create("Police Cruiser (Полиция)", VehicleHash.Police),
        Tuple.Create("FIB Buffalo (ФБР)", VehicleHash.FBI),
        Tuple.Create("Rhino (Танк)", VehicleHash.Rhino),
        Tuple.Create("Buzzard (Вертолёт)", VehicleHash.Buzzard),
        Tuple.Create("Hydra (Истребитель)", VehicleHash.Hydra),
        Tuple.Create("Lazer (Истребитель)", VehicleHash.Lazer),
        Tuple.Create("BMX (Велосипед)", VehicleHash.BMX)
    };

    // --- Список всех основных пушек GTA V Legacy ---
    private readonly WeaponHash[] allWeapons = new WeaponHash[]
    {
        WeaponHash.Knife, WeaponHash.Nightstick, WeaponHash.Hammer, WeaponHash.Bat,
        WeaponHash.Crowbar, WeaponHash.GolfClub, WeaponHash.Bottle, WeaponHash.Dagger,
        WeaponHash.Hatchet, WeaponHash.KnuckleDuster, WeaponHash.Machete, WeaponHash.Flashlight,
        WeaponHash.Pistol, WeaponHash.CombatPistol, WeaponHash.APPistol, WeaponHash.Pistol50,
        WeaponHash.SNSPistol, WeaponHash.HeavyPistol, WeaponHash.VintagePistol, WeaponHash.StunGun,
        WeaponHash.FlareGun, WeaponHash.MarksmanPistol, WeaponHash.Revolver,
        WeaponHash.MicroSMG, WeaponHash.SMG, WeaponHash.AssaultSMG, WeaponHash.CombatPDW,
        WeaponHash.MG, WeaponHash.CombatMG, WeaponHash.Gusenberg,
        WeaponHash.AssaultRifle, WeaponHash.CarbineRifle, WeaponHash.AdvancedRifle,
        WeaponHash.SpecialCarbine, WeaponHash.BullpupRifle, WeaponHash.CompactRifle,
        WeaponHash.PumpShotgun, WeaponHash.SawnOffShotgun, WeaponHash.AssaultShotgun,
        WeaponHash.BullpupShotgun, WeaponHash.Musket, WeaponHash.HeavyShotgun,
        WeaponHash.SniperRifle, WeaponHash.HeavySniper, WeaponHash.MarksmanRifle,
        WeaponHash.RPG, WeaponHash.GrenadeLauncher, WeaponHash.Minigun,
        WeaponHash.Firework, WeaponHash.Railgun, WeaponHash.HomingLauncher,
        WeaponHash.Grenade, WeaponHash.StickyBomb, WeaponHash.ProximityMine,
        WeaponHash.BZGas, WeaponHash.Molotov, WeaponHash.SmokeGrenade, WeaponHash.PetrolCan
    };

    private class MenuItem
    {
        public string Label;
        public bool IsToggle;
        public Func<bool> GetState;
        public Action OnActivate;

        public MenuItem(string label, Action onActivate)
        {
            Label = label;
            IsToggle = false;
            OnActivate = onActivate;
        }

        public MenuItem(string label, Func<bool> getState, Action onActivate)
        {
            Label = label;
            IsToggle = true;
            GetState = getState;
            OnActivate = onActivate;
        }
    }

    public SasnyTrainer()
    {
        Tick += OnTick;
        KeyDown += OnKeyDown;
        ShowHint("SASNY V1.0 загружен!\nНажмите [F9], чтобы открыть меню.", 7000);
    }

    private void ShowHint(string text, int durationMs = 10000)
    {
        hintText = text;
        hintEndTime = Game.GameTime + durationMs;
    }

    private List<MenuItem> GetCurrentItems()
    {
        var items = new List<MenuItem>();

        if (currentMenu == 0) // Главное меню
        {
            items.Add(new MenuItem("Игрок  >", () => OpenSubMenu(1)));
            items.Add(new MenuItem("Оружие  >", () => OpenSubMenu(2)));
            items.Add(new MenuItem("Машины  >", () => OpenSubMenu(3)));
        }
        else if (currentMenu == 1) // Игрок
        {
            items.Add(new MenuItem("Бессмертие", () => godMode, () =>
            {
                godMode = !godMode;
                Ped ped = Game.Player.Character;
                if (!godMode)
                {
                    ped.IsInvincible = false;
                    Function.Call(Hash.SET_PLAYER_INVINCIBLE, Game.Player.Handle, false);
                }
            }));

            items.Add(new MenuItem("Большой прыжок x10", () => superJump, () =>
            {
                superJump = !superJump;
            }));

            items.Add(new MenuItem("Быстрый бег x3", () => fastRun, () =>
            {
                fastRun = !fastRun;
                if (!fastRun)
                {
                    Function.Call(Hash.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER, Game.Player.Handle, 1.0f);
                }
            }));

            items.Add(new MenuItem("Убрать розыск (0 звёзд)", () =>
            {
                Game.Player.WantedLevel = 0;
                ShowHint("Розыск сброшен!", 3000);
            }));

            items.Add(new MenuItem("Добавить звезду (+1) [" + Game.Player.WantedLevel + "/5]", () =>
            {
                if (neverWanted)
                {
                    neverWanted = false;
                    Game.MaxWantedLevel = 5;
                    Function.Call(Hash.SET_POLICE_IGNORE_PLAYER, Game.Player.Handle, false);
                }
                int next = Game.Player.WantedLevel + 1;
                if (next > 5) next = 5;
                Game.Player.WantedLevel = next;
            }));

            items.Add(new MenuItem("Полиции пофиг (Без розыска)", () => neverWanted, () =>
            {
                neverWanted = !neverWanted;
                if (neverWanted)
                {
                    Game.Player.WantedLevel = 0;
                    Game.MaxWantedLevel = 0;
                    Function.Call(Hash.SET_POLICE_IGNORE_PLAYER, Game.Player.Handle, true);
                }
                else
                {
                    Game.MaxWantedLevel = 5;
                    Function.Call(Hash.SET_POLICE_IGNORE_PLAYER, Game.Player.Handle, false);
                }
            }));

            items.Add(new MenuItem("Полёт (WASD + Мышь)", () => flyMode, () =>
            {
                flyMode = !flyMode;
                Ped ped = Game.Player.Character;
                if (flyMode)
                {
                    ped.FreezePosition = true;
                    Function.Call(Hash.SET_ENTITY_HAS_GRAVITY, ped.Handle, false);
                    ShowHint("Полёт включён!\nWASD + Мышь — полёт\nShift — быстрее | Пробел/Ctrl — вверх/вниз", 10000);
                }
                else
                {
                    ped.FreezePosition = false;
                    Function.Call(Hash.SET_ENTITY_HAS_GRAVITY, ped.Handle, true);
                }
            }));

            items.Add(new MenuItem("Режим Ragdoll (клавиша P)", () => ragdollMode, () =>
            {
                ragdollMode = !ragdollMode;
                if (ragdollMode)
                {
                    ShowHint("Режим Ragdoll включён!\nНажмите клавишу [P], чтобы упасть в рэгдолл.", 10000);
                }
            }));
        }
        else if (currentMenu == 2) // Оружие
        {
            items.Add(new MenuItem("Выдать всё оружие (с патронами)", () =>
            {
                Ped ped = Game.Player.Character;
                foreach (WeaponHash w in allWeapons)
                {
                    ped.Weapons.Give(w, 9999, false, true);
                }
                ShowHint("Всё оружие выдано с полными патронами!", 4000);
            }));

            items.Add(new MenuItem("Огненные пули", () => fireAmmo, () =>
            {
                fireAmmo = !fireAmmo;
            }));

            items.Add(new MenuItem("Убрать всё оружие", () =>
            {
                Game.Player.Character.Weapons.RemoveAll();
                ShowHint("Всё оружие удалено.", 3000);
            }));

            items.Add(new MenuItem("Взрывные пули", () => explosiveAmmo, () =>
            {
                explosiveAmmo = !explosiveAmmo;
            }));
        }
        else if (currentMenu == 3) // Машины
        {
            items.Add(new MenuItem("Выбрать машину  >", () => OpenSubMenu(4)));

            items.Add(new MenuItem("Полёт на машине (Пробел)", () => carFly, () =>
            {
                carFly = !carFly;
                if (carFly)
                {
                    ShowHint("Полёт на машине включён!\nЗажмите [ПРОБЕЛ] в авто, чтобы взлететь.\nОтпустите — чтобы падать.", 10000);
                }
            }));

            items.Add(new MenuItem("Машина не ломается", () => carGodMode, () =>
            {
                carGodMode = !carGodMode;
                Ped ped = Game.Player.Character;
                if (ped.IsInVehicle())
                {
                    Vehicle v = ped.CurrentVehicle;
                    if (carGodMode)
                    {
                        v.Repair();
                    }
                    else
                    {
                        v.IsInvincible = false;
                        v.CanBeVisiblyDamaged = true;
                        Function.Call(Hash.SET_ENTITY_PROOFS, v.Handle, false, false, false, false, false, false, false, false);
                    }
                }
            }));

            items.Add(new MenuItem("Цвет машины  >", () => OpenSubMenu(5)));
        }
        else if (currentMenu == 4) // Выбор машины
        {
            foreach (var entry in vehicleList)
            {
                VehicleHash hash = entry.Item2;
                string name = entry.Item1;
                items.Add(new MenuItem(name, () => SpawnVehicle(hash, name)));
            }
        }
        else if (currentMenu == 5) // Цвет машины
        {
            items.Add(new MenuItem("Радужный (Переливается)", () => rainbowCar, () =>
            {
                rainbowCar = !rainbowCar;
                if (rainbowCar)
                {
                    ShowHint("Радужный цвет машины включён!", 4000);
                }
            }));
            items.Add(new MenuItem("Красный", () => SetCarColor(220, 20, 20, "Красный")));
            items.Add(new MenuItem("Синий", () => SetCarColor(20, 90, 255, "Синий")));
            items.Add(new MenuItem("Чёрный", () => SetCarColor(10, 10, 10, "Чёрный")));
            items.Add(new MenuItem("Фиолетовый", () => SetCarColor(135, 30, 220, "Фиолетовый")));
            items.Add(new MenuItem("Розовый", () => SetCarColor(255, 70, 180, "Розовый")));
            items.Add(new MenuItem("Зелёный", () => SetCarColor(25, 200, 60, "Зелёный")));
            items.Add(new MenuItem("Оранжевый", () => SetCarColor(255, 120, 10, "Оранжевый")));
        }

        return items;
    }

    private string GetCurrentMenuTitle()
    {
        switch (currentMenu)
        {
            case 1: return "ИГРОК";
            case 2: return "ОРУЖИЕ";
            case 3: return "МАШИНЫ";
            case 4: return "ВЫБОР МАШИНЫ";
            case 5: return "ЦВЕТ МАШИНЫ";
            default: return "ГЛАВНОЕ МЕНЮ";
        }
    }

    private void OpenSubMenu(int menuId)
    {
        currentMenu = menuId;
        selectedIndex = 0;
        scrollOffset = 0;
    }

    private void GoBack()
    {
        if (currentMenu == 4 || currentMenu == 5)
        {
            OpenSubMenu(3);
        }
        else if (currentMenu > 0)
        {
            OpenSubMenu(0);
        }
        else
        {
            menuOpen = false;
        }
    }

    private void SpawnVehicle(VehicleHash hash, string name)
    {
        Ped ped = Game.Player.Character;
        Model model = new Model(hash);
        model.Request(2000);
        if (!model.IsLoaded)
        {
            ShowHint("Не удалось загрузить авто: " + name, 3000);
            return;
        }

        Vector3 spawnPos = ped.Position + ped.ForwardVector * 5.0f;
        Vehicle veh = World.CreateVehicle(model, spawnPos, ped.Heading);
        if (veh != null)
        {
            veh.PlaceOnGround();
            ped.SetIntoVehicle(veh, VehicleSeat.Driver);
            ShowHint("Заспавнена машина: " + name, 3000);
        }
        model.MarkAsNoLongerNeeded();
    }

    private void SetCarColor(int r, int g, int b, string colorName)
    {
        rainbowCar = false;
        Ped ped = Game.Player.Character;
        if (!ped.IsInVehicle())
        {
            ShowHint("Сядьте в машину, чтобы сменить цвет!", 4000);
            return;
        }

        Vehicle veh = ped.CurrentVehicle;
        Function.Call(Hash.SET_VEHICLE_CUSTOM_PRIMARY_COLOUR, veh.Handle, r, g, b);
        Function.Call(Hash.SET_VEHICLE_CUSTOM_SECONDARY_COLOUR, veh.Handle, r, g, b);
        ShowHint("Цвет машины: " + colorName, 3000);
    }

    private void OnKeyDown(object sender, KeyEventArgs e)
    {
        if (e.KeyCode == Keys.F9)
        {
            menuOpen = !menuOpen;
            return;
        }

        // Клавиша P для Ragdoll
        if (e.KeyCode == Keys.P && ragdollMode)
        {
            Ped ped = Game.Player.Character;
            if (!ped.IsInVehicle() && !flyMode)
            {
                Function.Call(Hash.SET_PED_TO_RAGDOLL, ped.Handle, 4000, 4000, 0, true, true, false);
            }
        }

        if (!menuOpen) return;

        var items = GetCurrentItems();
        if (items.Count == 0) return;

        if (e.KeyCode == Keys.Down || e.KeyCode == Keys.NumPad2)
        {
            selectedIndex++;
            if (selectedIndex >= items.Count)
            {
                selectedIndex = 0;
                scrollOffset = 0;
            }
            else if (selectedIndex >= scrollOffset + MaxVisibleItems)
            {
                scrollOffset = selectedIndex - MaxVisibleItems + 1;
            }
        }
        else if (e.KeyCode == Keys.Up || e.KeyCode == Keys.NumPad8)
        {
            selectedIndex--;
            if (selectedIndex < 0)
            {
                selectedIndex = items.Count - 1;
                scrollOffset = Math.Max(0, items.Count - MaxVisibleItems);
            }
            else if (selectedIndex < scrollOffset)
            {
                scrollOffset = selectedIndex;
            }
        }
        else if (e.KeyCode == Keys.Enter || e.KeyCode == Keys.NumPad5)
        {
            if (selectedIndex >= 0 && selectedIndex < items.Count && items[selectedIndex].OnActivate != null)
            {
                items[selectedIndex].OnActivate();
            }
        }
        else if (e.KeyCode == Keys.Back || e.KeyCode == Keys.NumPad0)
        {
            GoBack();
        }
    }

    private void OnTick(object sender, EventArgs e)
    {
        UpdatePlayerFeatures();
        UpdateWeaponFeatures();
        UpdateVehicleFeatures();

        if (menuOpen)
        {
            Game.DisableControlThisFrame(0, GTA.Control.Phone);
            DrawMenu();
        }

        DrawHint();
    }

    private void UpdatePlayerFeatures()
    {
        Ped ped = Game.Player.Character;

        // Бессмертие
        if (godMode)
        {
            ped.IsInvincible = true;
            Function.Call(Hash.SET_PLAYER_INVINCIBLE, Game.Player.Handle, true);
            if (ped.Health < ped.MaxHealth) ped.Health = ped.MaxHealth;
        }

        // Большой прыжок x10
        if (superJump)
        {
            Function.Call(Hash.SET_SUPER_JUMP_THIS_FRAME, Game.Player.Handle);
            bool jumping = Function.Call<bool>(Hash.IS_PED_JUMPING, ped.Handle);
            if (jumping && !wasJumping)
            {
                Vector3 vel = ped.Velocity;
                ped.Velocity = new Vector3(vel.X * 1.3f, vel.Y * 1.3f, vel.Z + 22.0f);
            }
            wasJumping = jumping;
        }
        else
        {
            wasJumping = false;
        }

        // Быстрый бег x3
        if (fastRun)
        {
            Function.Call(Hash.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER, Game.Player.Handle, 1.49f);
            if (ped.IsSprinting && !ped.IsInVehicle() && !ped.IsInAir)
            {
                Vector3 fwd = ped.ForwardVector;
                Vector3 vel = ped.Velocity;
                ped.Velocity = new Vector3(fwd.X * 16.0f, fwd.Y * 16.0f, vel.Z);
            }
        }

        // Полиции пофиг
        if (neverWanted)
        {
            if (Game.Player.WantedLevel > 0) Game.Player.WantedLevel = 0;
            Game.MaxWantedLevel = 0;
            Function.Call(Hash.SET_POLICE_IGNORE_PLAYER, Game.Player.Handle, true);
        }

        // Полёт (WASD + Мышь)
        if (flyMode)
        {
            ped.FreezePosition = true;
            Function.Call(Hash.SET_ENTITY_HAS_GRAVITY, ped.Handle, false);

            Vector3 camDir = GameplayCamera.Direction;
            Vector3 camRight = Vector3.Cross(camDir, Vector3.WorldUp);
            if (camRight.Length() > 0.001f) camRight.Normalize();

            float speed = Game.IsKeyPressed(Keys.ShiftKey) ? 1.8f : 0.65f;

            Vector3 move = Vector3.Zero;
            if (Game.IsKeyPressed(Keys.W)) move += camDir;
            if (Game.IsKeyPressed(Keys.S)) move -= camDir;
            if (Game.IsKeyPressed(Keys.D)) move += camRight;
            if (Game.IsKeyPressed(Keys.A)) move -= camRight;
            if (Game.IsKeyPressed(Keys.Space)) move += Vector3.WorldUp;
            if (Game.IsKeyPressed(Keys.ControlKey)) move -= Vector3.WorldUp;

            if (move.Length() > 0.01f)
            {
                move.Normalize();
                ped.Position = ped.Position + move * speed;
            }

            ped.Heading = GameplayCamera.Rotation.Z;
        }
    }

    private void UpdateWeaponFeatures()
    {
        if (fireAmmo)
        {
            Function.Call(Hash.SET_FIRE_AMMO_THIS_FRAME, Game.Player.Handle);
        }

        if (explosiveAmmo)
        {
            Function.Call(Hash.SET_EXPLOSIVE_AMMO_THIS_FRAME, Game.Player.Handle);
        }
    }

    private void UpdateVehicleFeatures()
    {
        Ped ped = Game.Player.Character;
        if (!ped.IsInVehicle()) return;

        Vehicle veh = ped.CurrentVehicle;

        // Полёт на машине на Пробел
        if (carFly)
        {
            if (Game.IsKeyPressed(Keys.Space))
            {
                Vector3 vel = veh.Velocity;
                float targetZ = Math.Min(vel.Z + 1.2f, 22.0f);
                veh.Velocity = new Vector3(vel.X, vel.Y, targetZ);
            }
        }

        // Неразрушимая машина
        if (carGodMode)
        {
            veh.IsInvincible = true;
            veh.CanBeVisiblyDamaged = false;
            Function.Call(Hash.SET_ENTITY_PROOFS, veh.Handle, true, true, true, true, true, true, true, true);
            veh.EngineHealth = 1000f;
            veh.BodyHealth = 1000f;
            veh.PetrolTankHealth = 1000f;
        }

        // Радужный цвет
        if (rainbowCar)
        {
            rainbowHue += 1.5f;
            if (rainbowHue >= 360f) rainbowHue = 0f;
            Color c = HsvToRgb(rainbowHue, 1.0f, 1.0f);
            Function.Call(Hash.SET_VEHICLE_CUSTOM_PRIMARY_COLOUR, veh.Handle, c.R, c.G, c.B);
            Function.Call(Hash.SET_VEHICLE_CUSTOM_SECONDARY_COLOUR, veh.Handle, c.R, c.G, c.B);
        }
    }

    private void DrawMenu()
    {
        var items = GetCurrentItems();
        int visibleCount = Math.Min(items.Count, MaxVisibleItems);

        int x = 22;
        int y = 22;
        int width = 310;
        int headerHeight = 52;
        int subHeaderHeight = 26;
        int itemHeight = 30;
        int footerHeight = 24;

        // Пульсация для свечения заголовка и мигания кружков
        double pulse = (Math.Sin(Game.GameTime / 220.0) + 1.0) * 0.5;
        int glowAlpha = (int)(120 + pulse * 135);

        // Внешняя светящаяся рамка вокруг заголовка
        new UIRectangle(
            new Point(x - 2, y - 2),
            new Size(width + 4, headerHeight + 4),
            Color.FromArgb(glowAlpha, 0, 220, 255)
        ).Draw();

        // Фон заголовка
        new UIRectangle(
            new Point(x, y),
            new Size(width, headerHeight),
            Color.FromArgb(240, 14, 18, 28)
        ).Draw();

        // Светящийся жирный текст SASNY V1.0
        Color glowTextColor = Color.FromArgb((int)(90 + pulse * 100), 0, 235, 255);
        new UIText(
            "SASNY V1.0",
            new Point(x + width / 2 + 2, y + 8),
            0.78f,
            glowTextColor,
            GTA.Font.ChaletComprimeCologne,
            true
        ).Draw();

        Color mainTitleColor = Color.FromArgb(255, (int)(180 + pulse * 75), 255, 255);
        new UIText(
            "SASNY V1.0",
            new Point(x + width / 2, y + 6),
            0.78f,
            mainTitleColor,
            GTA.Font.ChaletComprimeCologne,
            true
        ).Draw();

        // Подзаголовок (текущий каталог)
        int subY = y + headerHeight;
        new UIRectangle(
            new Point(x, subY),
            new Size(width, subHeaderHeight),
            Color.FromArgb(230, 22, 28, 42)
        ).Draw();

        new UIText(
            GetCurrentMenuTitle() + " (" + (selectedIndex + 1) + "/" + items.Count + ")",
            new Point(x + 12, subY + 4),
            0.34f,
            Color.FromArgb(255, 0, 210, 255),
            GTA.Font.ChaletLondon,
            false
        ).Draw();

        // Пункты меню
        int listY = subY + subHeaderHeight;
        for (int i = 0; i < visibleCount; i++)
        {
            int idx = scrollOffset + i;
            if (idx >= items.Count) break;

            MenuItem item = items[idx];
            bool isSelected = (idx == selectedIndex);
            int iy = listY + i * itemHeight;

            Color bgColor = isSelected
                ? Color.FromArgb(235, 35, 110, 160)
                : Color.FromArgb(215, 16, 18, 24);

            new UIRectangle(
                new Point(x, iy),
                new Size(width, itemHeight),
                bgColor
            ).Draw();

            // Акцентная полоска слева на выбранном пункте
            if (isSelected)
            {
                new UIRectangle(
                    new Point(x, iy),
                    new Size(4, itemHeight),
                    Color.FromArgb(255, 0, 235, 255)
                ).Draw();
            }

            Color textColor = isSelected ? Color.White : Color.FromArgb(230, 220, 225, 235);
            new UIText(
                item.Label,
                new Point(x + 12, iy + 5),
                0.35f,
                textColor,
                GTA.Font.ChaletLondon,
                false
            ).Draw();

            // Мигающий зелёный / красный кружок для переключателей
            if (item.IsToggle && item.GetState != null)
            {
                bool active = item.GetState();
                int blinkAlpha = (int)(110 + pulse * 145);
                Color dotColor = active
                    ? Color.FromArgb(blinkAlpha, 40, 255, 95)
                    : Color.FromArgb(blinkAlpha, 255, 45, 55);

                DrawBlinkingDot(x + width - 20, iy + itemHeight / 2, dotColor);
            }
        }

        // Нижняя подсказка управления
        int footY = listY + visibleCount * itemHeight;
        new UIRectangle(
            new Point(x, footY),
            new Size(width, footerHeight),
            Color.FromArgb(230, 12, 14, 20)
        ).Draw();

        new UIText(
            "Стрелки: выбор | Enter: ОК | Backspace: назад | F9: скрыть",
            new Point(x + width / 2, footY + 4),
            0.25f,
            Color.FromArgb(190, 170, 185, 205),
            GTA.Font.ChaletLondon,
            true
        ).Draw();
    }

    // Рисуем аккуратный круглый индикатор
    private void DrawBlinkingDot(int cx, int cy, Color color)
    {
        Color halo = Color.FromArgb(color.A / 3, color.R, color.G, color.B);
        new UIRectangle(new Point(cx - 7, cy - 7), new Size(14, 14), halo).Draw();
        new UIRectangle(new Point(cx - 5, cy - 3), new Size(10, 6), color).Draw();
        new UIRectangle(new Point(cx - 3, cy - 5), new Size(6, 10), color).Draw();
    }

    private void DrawHint()
    {
        if (string.IsNullOrEmpty(hintText) || Game.GameTime > hintEndTime) return;

        int boxW = 350;
        int boxH = 74;
        int bx = GTA.UI.WIDTH - boxW - 22;
        int by = 22;

        new UIRectangle(
            new Point(bx - 2, by - 2),
            new Size(boxW + 4, boxH + 4),
            Color.FromArgb(180, 0, 220, 255)
        ).Draw();

        new UIRectangle(
            new Point(bx, by),
            new Size(boxW, boxH),
            Color.FromArgb(230, 14, 18, 28)
        ).Draw();

        new UIText(
            hintText,
            new Point(bx + 12, by + 10),
            0.34f,
            Color.White,
            GTA.Font.ChaletLondon,
            false
        ).Draw();
    }

    private Color HsvToRgb(float h, float s, float v)
    {
        int hi = (int)Math.Floor(h / 60f) % 6;
        float f = h / 60f - (float)Math.Floor(h / 60f);

        int vi = (int)(v * 255);
        int p = (int)(v * (1 - s) * 255);
        int q = (int)(v * (1 - f * s) * 255);
        int t = (int)(v * (1 - (1 - f) * s) * 255);

        switch (hi)
        {
            case 0: return Color.FromArgb(255, vi, t, p);
            case 1: return Color.FromArgb(255, q, vi, p);
            case 2: return Color.FromArgb(255, p, vi, t);
            case 3: return Color.FromArgb(255, p, q, vi);
            case 4: return Color.FromArgb(255, t, p, vi);
            default: return Color.FromArgb(255, vi, p, q);
        }
    }
}
