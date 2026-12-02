using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Windows.Forms;
using GTA;
using GTA.Math;
using GTA.Native;
using GTA.UI;

public class SasnyTrainer : Script
{
    // --- Состояние меню ---
    // 0 = Главное, 1 = Игрок, 2 = Оружие, 3 = Машины, 4 = Выбор авто, 5 = Цвет авто,
    // 6 = Скины, 7 = Скины: Люди, 8 = Скины: Животные, 9 = Настройка скина,
    // 10 = Толпа, 11 = Толпа: Выбор человека, 12 = Толпа: Выбор животного
    private bool menuOpen = false;
    private int currentMenu = 0;
    private int selectedIndex = 0;
    private int scrollOffset = 0;
    private const int MaxVisibleItems = 10;

    // --- Подсказка в правом верхнем углу ---
    private string hintText = "";
    private int hintEndTime = 0;
    private bool scriptReady = false;
    private int readyCheckStart = 0;
    private Action pendingAction = null;
    private int lastSkinChangeTime = 0;

    // --- Функции: Игрок ---
    private bool godMode = false;
    private bool superJump = false;
    private bool fastRun = false;
    private bool neverWanted = false;
    private bool flyMode = false;
    private bool ragdollMode = false;
    private bool slowMoEnabled = false;
    private bool slowMoActive = false;
    private bool wasJumping = false;

    // --- Режим Халка (Hulk Mode) ---
    private bool hulkMode = false;
    private Vehicle hulkHeldCar = null;
    private bool hulkWasInAir = false;
    private bool hulkWasJumping = false;
    private int hulkLastStepShake = 0;
    private int hulkLastPunchTime = 0;

    // --- Функции: Оружие ---
    private bool fireAmmo = false;
    private bool explosiveAmmo = false;

    // --- Функции: Машины ---
    private bool carFly = false;
    private bool carGodMode = false;
    private bool carTurbo = false;
    private bool rainbowCar = false;
    private float rainbowHue = 0f;

    // --- Настройка скина ---
    private int hairStyle = 0;
    private int hairColor = 0;
    private int beardStyle = 0;
    private int beardColor = 0;
    private int topStyle = 0;
    private int legsStyle = 0;
    private int shoesStyle = 0;
    private int hatStyle = 0;

    // --- Толпа ---
    private string selectedCrowdModel = "s_m_y_swat_01";
    private string selectedCrowdName = "Спецназ SWAT";
    private bool selectedCrowdIsAnimal = false;
    private readonly List<Ped> allies = new List<Ped>();
    private readonly List<Ped> enemies = new List<Ped>();
    private readonly Random crowdRng = new Random();
    private const int MaxCrowdPerSide = 15;
    private RelationshipGroup allyRelGroup;
    private RelationshipGroup enemyRelGroup;
    private bool relGroupsInit = false;

    // --- Карта ---
    private bool revealMap = false;

    // --- Разное (Погода и Хаос) ---
    private bool chaosMode = false;
    private int lastChaosTick = 0;

    // --- Космос (Луна, Марс, Земля — безопасная высота 1800м далеко над океаном) ---
    private bool spaceMode = false;
    private bool inSpace = false;
    private int spaceEnterTime = 0;
    private Vector3 savedEarthPos = new Vector3(-75f, -818f, 326f);
    private readonly List<Prop> spaceProps = new List<Prop>();
    private readonly List<Ped> spaceHumans = new List<Ped>();
    private readonly Vector3 spaceSpawnPos = new Vector3(4800f, 4800f, 1805f);
    private readonly Vector3 earthPlanetPos = new Vector3(4800f, 4660f, 1770f);
    private readonly Vector3 moonPlanetPos = new Vector3(4690f, 4910f, 1800f);
    private readonly Vector3 marsPlanetPos = new Vector3(4910f, 4910f, 1805f);
    private bool spaceHumansHostile = false;

    // --- Список машин для спавна (GTA V Legacy) ---
    private readonly List<Tuple<string, string>> vehicleList = new List<Tuple<string, string>>
    {
        Tuple.Create("Adder (Суперкар)", "adder"),
        Tuple.Create("Zentorno (Суперкар)", "zentorno"),
        Tuple.Create("T20 (Суперкар)", "t20"),
        Tuple.Create("Osiris (Суперкар)", "osiris"),
        Tuple.Create("Entity XF (Суперкар)", "entityxf"),
        Tuple.Create("Turismo R (Суперкар)", "turismor"),
        Tuple.Create("Infernus (Суперкар)", "infernus"),
        Tuple.Create("Bullet (Суперкар)", "bullet"),
        Tuple.Create("Cheetah (Суперкар)", "cheetah"),
        Tuple.Create("Kuruma Броня (Спорт)", "kuruma2"),
        Tuple.Create("Elegy RH8 (Спорт)", "elegy2"),
        Tuple.Create("Sultan (Спорт)", "sultan"),
        Tuple.Create("Comet (Спорт)", "comet2"),
        Tuple.Create("Jester (Спорт)", "jester"),
        Tuple.Create("Massacro (Спорт)", "massacro"),
        Tuple.Create("Banshee (Спорт)", "banshee"),
        Tuple.Create("Feltzer (Спорт)", "feltzer2"),
        Tuple.Create("Dominator (Маслкар)", "dominator"),
        Tuple.Create("Sabre Turbo (Маслкар)", "sabregt"),
        Tuple.Create("Duke O'Death (Броня)", "dukes2"),
        Tuple.Create("Insurgent (Внедорожник)", "insurgent2"),
        Tuple.Create("Sandking XL (Внедорожник)", "sandking"),
        Tuple.Create("Dubsta 6x6 (Внедорожник)", "dubsta3"),
        Tuple.Create("Bati 801 (Мотоцикл)", "bati"),
        Tuple.Create("Hakuchou (Мотоцикл)", "hakuchou"),
        Tuple.Create("Sanchez (Кроссовый)", "sanchez"),
        Tuple.Create("Police Cruiser (Полиция)", "police"),
        Tuple.Create("FIB Buffalo (ФБР)", "fbi"),
        Tuple.Create("Rhino (Танк)", "rhino"),
        Tuple.Create("Buzzard (Вертолёт)", "buzzard"),
        Tuple.Create("Hydra (Истребитель)", "hydra"),
        Tuple.Create("Lazer (Истребитель)", "lazer"),
        Tuple.Create("BMX (Велосипед)", "bmx")
    };

    // --- Список скинов: Люди ---
    private readonly List<Tuple<string, string>> humanSkins = new List<Tuple<string, string>>
    {
        Tuple.Create("Франклин", "player_one"),
        Tuple.Create("Майкл", "player_zero"),
        Tuple.Create("Тревор", "player_two"),
        Tuple.Create("Онлайн Мужчина (Кастом)", "mp_m_freemode_01"),
        Tuple.Create("Онлайн Женщина (Кастом)", "mp_f_freemode_01"),
        Tuple.Create("Спецназ SWAT", "s_m_y_swat_01"),
        Tuple.Create("Военный", "s_m_y_marine_01"),
        Tuple.Create("Агент ФБР", "mp_m_fibsec_01"),
        Tuple.Create("Полицейский", "s_m_y_cop_01"),
        Tuple.Create("Телохранитель", "s_m_m_highsec_01"),
        Tuple.Create("Бандит Ballas", "g_m_y_ballasout_01"),
        Tuple.Create("Бандит Families", "g_m_y_famca_01"),
        Tuple.Create("Бандит Vagos", "g_m_y_mexgoon_01"),
        Tuple.Create("Клоун", "s_m_y_clown_01"),
        Tuple.Create("Инопланетянин", "s_m_m_movalien_01"),
        Tuple.Create("Космонавт", "s_m_m_movspace_01"),
        Tuple.Create("Бизнесмен", "a_m_y_business_01"),
        Tuple.Create("Пожарный", "s_m_y_fireman_01"),
        Tuple.Create("Медик", "s_m_m_paramedic_01")
    };

    // --- Список скинов: Животные ---
    private readonly List<Tuple<string, string>> animalSkins = new List<Tuple<string, string>>
    {
        Tuple.Create("Собака Чоп", "a_c_chop"),
        Tuple.Create("Ротвейлер", "a_c_rottweiler"),
        Tuple.Create("Хаски", "a_c_husky"),
        Tuple.Create("Ретривер", "a_c_retriever"),
        Tuple.Create("Пудель", "a_c_poodle"),
        Tuple.Create("Кот", "a_c_cat_01"),
        Tuple.Create("Пума (Хищник)", "a_c_mtlion"),
        Tuple.Create("Койот", "a_c_coyote"),
        Tuple.Create("Олень", "a_c_deer"),
        Tuple.Create("Кабан", "a_c_boar"),
        Tuple.Create("Корова", "a_c_cow"),
        Tuple.Create("Свинья", "a_c_pig"),
        Tuple.Create("Обезьяна", "a_c_chimp"),
        Tuple.Create("Курица", "a_c_hen"),
        Tuple.Create("Чайка", "a_c_seagull")
    };

    // --- Скачанные пользовательские модели (из scripts\SasnyModels.txt) ---
    private readonly List<Tuple<string, string>> customModels = new List<Tuple<string, string>>();
    private readonly string customModelsFile = @"scripts\SasnyModels.txt";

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
            items.Add(new MenuItem("Скины  >", () => OpenSubMenu(6)));
            items.Add(new MenuItem("Толпа  >", () => OpenSubMenu(10)));
            items.Add(new MenuItem("Карта  >", () => OpenSubMenu(13)));
            items.Add(new MenuItem("Разное  >", () => OpenSubMenu(14)));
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
                    ped.IsPositionFrozen = true;
                    Function.Call(Hash.SET_ENTITY_HAS_GRAVITY, ped.Handle, false);
                    ShowHint("Полёт включён!\nWASD + Мышь — полёт\nShift — быстрее | Пробел/Ctrl — вверх/вниз", 10000);
                }
                else
                {
                    ped.IsPositionFrozen = false;
                    Function.Call(Hash.SET_ENTITY_HAS_GRAVITY, ped.Handle, true);
                }
            }));

            items.Add(new MenuItem("Режим Ragdoll (клавиша O)", () => ragdollMode, () =>
            {
                ragdollMode = !ragdollMode;
                if (ragdollMode)
                {
                    ShowHint("Режим Ragdoll включён!\nНажмите клавишу [O], чтобы упасть в рэгдолл.", 10000);
                }
            }));

            items.Add(new MenuItem("Slow-Mo (клавиша I)", () => slowMoEnabled, () =>
            {
                slowMoEnabled = !slowMoEnabled;
                if (slowMoEnabled)
                {
                    ShowHint("Slow-Mo включён!\nНажмите [I], чтобы замедлить время.\nЕщё раз [I] — вернуть обычную скорость.", 10000);
                }
                else
                {
                    slowMoActive = false;
                    Game.TimeScale = 1.0f;
                }
            }));

            items.Add(new MenuItem("Режим Халка (Hulk Mode)", () => hulkMode, () =>
            {
                hulkMode = !hulkMode;
                if (hulkMode)
                {
                    EnableHulkMode();
                }
                else
                {
                    DisableHulkMode();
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

            items.Add(new MenuItem("Турбо / Нитро (Shift)", () => carTurbo, () =>
            {
                carTurbo = !carTurbo;
                if (carTurbo)
                {
                    ShowHint("Турбо / Нитро включено!\nЗажмите [SHIFT] в машине для ускорения.\nОтпустите — чтобы выключить нитро.", 10000);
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
                string modelName = entry.Item2;
                string name = entry.Item1;
                items.Add(new MenuItem(name, () => SpawnVehicle(modelName, name)));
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
        else if (currentMenu == 6) // Скины
        {
            items.Add(new MenuItem("Скины: Люди  >", () => OpenSubMenu(7)));
            items.Add(new MenuItem("Скины: Животные  >", () => OpenSubMenu(8)));
            items.Add(new MenuItem("Скачанные модели  >", () =>
            {
                LoadCustomModels();
                OpenSubMenu(16);
            }));
            items.Add(new MenuItem("Настройка скина (Волосы/Одежда)  >", () => OpenSubMenu(9)));
        }
        else if (currentMenu == 7) // Скины: Люди
        {
            foreach (var entry in humanSkins)
            {
                string name = entry.Item1;
                string modelName = entry.Item2;
                items.Add(new MenuItem(name, () => ChangePlayerSkin(modelName, name)));
            }
        }
        else if (currentMenu == 8) // Скины: Животные
        {
            foreach (var entry in animalSkins)
            {
                string name = entry.Item1;
                string modelName = entry.Item2;
                items.Add(new MenuItem(name, () => ChangePlayerSkin(modelName, name)));
            }
        }
        else if (currentMenu == 9) // Настройка скина
        {
            items.Add(new MenuItem("Волосы / Причёска [" + hairStyle + "]", () => CycleComponent(2, ref hairStyle, "Причёска")));
            items.Add(new MenuItem("Цвет волос [" + hairColor + "]", () =>
            {
                hairColor = (hairColor + 1) % 64;
                Function.Call((Hash)0x4CFFC65454C93A49, Game.Player.Character.Handle, hairColor, hairColor);
                ShowHint("Цвет волос: " + hairColor + "\n(Лучше всего работает на Онлайн-скине)", 4000);
            }));
            items.Add(new MenuItem("Борода [" + beardStyle + "]", () =>
            {
                beardStyle = (beardStyle + 1) % 29;
                Function.Call(Hash.SET_PED_HEAD_OVERLAY, Game.Player.Character.Handle, 1, beardStyle, 1.0f);
                Function.Call((Hash)0x497BF74A7B9CB952, Game.Player.Character.Handle, 1, 1, beardColor, beardColor);
                ShowHint("Борода: " + beardStyle + "\n(Работает на Онлайн-скине)", 4000);
            }));
            items.Add(new MenuItem("Цвет бороды [" + beardColor + "]", () =>
            {
                beardColor = (beardColor + 1) % 64;
                Function.Call((Hash)0x497BF74A7B9CB952, Game.Player.Character.Handle, 1, 1, beardColor, beardColor);
                ShowHint("Цвет бороды: " + beardColor, 3000);
            }));
            items.Add(new MenuItem("Костюм / Верх [" + topStyle + "]", () => CycleComponent(11, ref topStyle, "Верх / Костюм")));
            items.Add(new MenuItem("Штаны [" + legsStyle + "]", () => CycleComponent(4, ref legsStyle, "Штаны")));
            items.Add(new MenuItem("Обувь [" + shoesStyle + "]", () => CycleComponent(6, ref shoesStyle, "Обувь")));
            items.Add(new MenuItem("Головной убор [" + hatStyle + "]", () => CycleProp(0, ref hatStyle, "Головной убор")));
            items.Add(new MenuItem("Случайный образ (Рандом)", () =>
            {
                Function.Call(Hash.SET_PED_RANDOM_COMPONENT_VARIATION, Game.Player.Character.Handle, false);
                ShowHint("Применён случайный образ!", 3000);
            }));
        }
        else if (currentMenu == 10) // Толпа
        {
            items.Add(new MenuItem("Выбран: " + selectedCrowdName, () => OpenSubMenu(11)));
            items.Add(new MenuItem("Выбрать человека  >", () => OpenSubMenu(11)));
            items.Add(new MenuItem("Выбрать животное  >", () => OpenSubMenu(12)));
            items.Add(new MenuItem("Заспавнить ЗА МЕНЯ [" + allies.Count + "]", () => SpawnCrowdPed(true)));
            items.Add(new MenuItem("Заспавнить ПРОТИВ МЕНЯ [" + enemies.Count + "]", () => SpawnCrowdPed(false)));
            items.Add(new MenuItem("Убрать всю толпу (Очистить)", () => ClearCrowd()));
        }
        else if (currentMenu == 11) // Толпа: Люди
        {
            foreach (var entry in humanSkins)
            {
                string name = entry.Item1;
                string modelName = entry.Item2;
                items.Add(new MenuItem(name, () =>
                {
                    selectedCrowdModel = modelName;
                    selectedCrowdName = name;
                    selectedCrowdIsAnimal = false;
                    ShowHint("Для толпы выбран: " + name, 3000);
                    OpenSubMenu(10);
                }));
            }
        }
        else if (currentMenu == 12) // Толпа: Животные
        {
            foreach (var entry in animalSkins)
            {
                string name = entry.Item1;
                string modelName = entry.Item2;
                items.Add(new MenuItem(name, () =>
                {
                    selectedCrowdModel = modelName;
                    selectedCrowdName = name;
                    selectedCrowdIsAnimal = true;
                    ShowHint("Для толпы выбрано: " + name, 3000);
                    OpenSubMenu(10);
                }));
            }
        }

        else if (currentMenu == 13) // Карта
        {
            items.Add(new MenuItem("Открыть всю карту (Убрать туман)", () => revealMap, () =>
            {
                revealMap = !revealMap;
                Function.Call((Hash)0x4B8F743A4A6D2FF8, revealMap); // SET_MINIMAP_HIDE_FOW
                if (revealMap)
                {
                    ShowHint("Вся карта открыта! Откройте ESC — тумана больше нет.", 4000);
                }
                else
                {
                    ShowHint("Туман карты возвращён.", 3000);
                }
            }));

            items.Add(new MenuItem("Телепорт на метку (На карте)", () => TeleportToWaypoint()));
        }
        else if (currentMenu == 14) // Разное
        {
            items.Add(new MenuItem("Погода  >", () => OpenSubMenu(15)));

            items.Add(new MenuItem("Хаос Мод (Безумие + Страшная погода)", () => chaosMode, () =>
            {
                chaosMode = !chaosMode;
                if (chaosMode)
                {
                    SetWeather("HALLOWEEN", "Страшная (Хаос)");
                    Function.Call((Hash)0x2587A48BC88DFADF, true); // SET_RIOT_MODE_ENABLED
                    ShowHint("ХАОС МОД ВКЛЮЧЁН!\nВсе NPC сошли с ума, небо потемнело в жуткий цвет!", 6000);
                }
                else
                {
                    Function.Call((Hash)0x2587A48BC88DFADF, false); // SET_RIOT_MODE_ENABLED
                    SetWeather("EXTRASUNNY", "Ясно");
                    ShowHint("Хаос Мод выключен. Спокойная погода возвращена.", 4000);
                }
            }));

            items.Add(new MenuItem("Космос (Взлёт > 1500м)", () => spaceMode, () =>
            {
                spaceMode = !spaceMode;
                if (spaceMode)
                {
                    ShowHint("Режим Космоса включён!\nВзлетите выше 1500м (на самолёте/авто/полёте)\n— и вы плавно попадёте в космос!", 10000);
                }
                else if (inSpace)
                {
                    ExitSpaceToEarth();
                }
            }));

            items.Add(new MenuItem("Телепорт сразу в Космос", () =>
            {
                spaceMode = true;
                if (!inSpace) EnterSpace();
            }));

            items.Add(new MenuItem("Вернуться на Землю", () =>
            {
                if (inSpace) ExitSpaceToEarth();
                else ShowHint("Вы уже на Земле!", 3000);
            }));
        }
        else if (currentMenu == 15) // Погода
        {
            items.Add(new MenuItem("Ясно / Солнечно", () => SetWeather("EXTRASUNNY", "Ясно")));
            items.Add(new MenuItem("Страшная (Хэллоуин)", () => SetWeather("HALLOWEEN", "Страшная (Хэллоуин)")));
            items.Add(new MenuItem("Гроза", () => SetWeather("THUNDER", "Гроза")));
            items.Add(new MenuItem("Дождь", () => SetWeather("RAIN", "Дождь")));
            items.Add(new MenuItem("Сильный туман", () => SetWeather("FOGGY", "Туман")));
            items.Add(new MenuItem("Снег (Зима)", () => SetWeather("XMAS", "Снег")));
            items.Add(new MenuItem("Пасмурно", () => SetWeather("OVERCAST", "Пасмурно")));
        }

        else if (currentMenu == 16) // Скачанные модели
        {
            items.Add(new MenuItem("Обновить список (SasnyModels.txt)", () =>
            {
                LoadCustomModels();
                ShowHint("Список обновлён! Найдено моделей: " + customModels.Count, 3000);
            }));

            foreach (var entry in customModels)
            {
                string name = entry.Item1;
                string modelName = entry.Item2;
                items.Add(new MenuItem(name, () => ChangePlayerSkin(modelName, name)));
            }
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
            case 6: return "СКИНЫ";
            case 7: return "СКИНЫ: ЛЮДИ";
            case 8: return "СКИНЫ: ЖИВОТНЫЕ";
            case 9: return "НАСТРОЙКА СКИНА";
            case 10: return "ТОЛПА";
            case 11: return "ТОЛПА: ЛЮДИ";
            case 12: return "ТОЛПА: ЖИВОТНЫЕ";
            case 13: return "КАРТА";
            case 14: return "РАЗНОЕ";
            case 15: return "ПОГОДА";
            case 16: return "СКАЧАННЫЕ МОДЕЛИ";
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
        else if (currentMenu == 7 || currentMenu == 8 || currentMenu == 9 || currentMenu == 16)
        {
            OpenSubMenu(6);
        }
        else if (currentMenu == 11 || currentMenu == 12)
        {
            OpenSubMenu(10);
        }
        else if (currentMenu == 15)
        {
            OpenSubMenu(14);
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

    private void SetWeather(string weatherType, string label)
    {
        Function.Call(Hash.CLEAR_OVERRIDE_WEATHER);
        Function.Call(Hash.CLEAR_WEATHER_TYPE_PERSIST);
        Function.Call(Hash.SET_WEATHER_TYPE_NOW_PERSIST, weatherType);
        ShowHint("Погода: " + label, 3000);
    }

    private void LoadCustomModels()
    {
        customModels.Clear();
        try
        {
            if (!File.Exists(customModelsFile))
            {
                string defaultContent =
                    "# Сюда вписывай свои скачанные 3D-модели в формате: Название в меню = имя_модели\r\n" +
                    "# Пример:\r\n" +
                    "Халк (замена) = u_m_y_imporage\r\n" +
                    "# Майкл Майерс = myers\r\n";
                File.WriteAllText(customModelsFile, defaultContent);
            }

            string[] lines = File.ReadAllLines(customModelsFile);
            foreach (string raw in lines)
            {
                string line = raw.Trim();
                if (string.IsNullOrEmpty(line) || line.StartsWith("#")) continue;

                string[] parts = line.Split(new char[] { '=' }, 2);
                if (parts.Length == 2)
                {
                    string displayName = parts[0].Trim();
                    string modelName = parts[1].Trim();
                    if (!string.IsNullOrEmpty(displayName) && !string.IsNullOrEmpty(modelName))
                    {
                        customModels.Add(Tuple.Create(displayName, modelName));
                    }
                }
            }
        }
        catch { }
    }

    private void ChangePlayerSkin(string modelName, string displayName)
    {
        if (Game.GameTime - lastSkinChangeTime < 1000)
        {
            ShowHint("Подождите 1 секунду перед следующей сменой скина!", 2000);
            return;
        }
        lastSkinChangeTime = Game.GameTime;

        Model model = new Model(modelName);
        model.Request(2000);
        if (!model.IsLoaded)
        {
            ShowHint("Не удалось загрузить скин: " + displayName, 3000);
            return;
        }

        Game.Player.ChangeModel(model);
        model.MarkAsNoLongerNeeded();
        hairStyle = 0; beardStyle = 0; topStyle = 0; legsStyle = 0; shoesStyle = 0; hatStyle = 0;
        ShowHint("Скин изменён: " + displayName, 4000);
    }

    private void CycleComponent(int componentId, ref int currentVal, string label)
    {
        Ped ped = Game.Player.Character;
        int max = Function.Call<int>(Hash.GET_NUMBER_OF_PED_DRAWABLE_VARIATIONS, ped.Handle, componentId);
        if (max <= 0)
        {
            ShowHint(label + ": недоступно для этого скина", 3000);
            return;
        }
        currentVal = (currentVal + 1) % max;
        Function.Call(Hash.SET_PED_COMPONENT_VARIATION, ped.Handle, componentId, currentVal, 0, 0);
        ShowHint(label + ": " + currentVal + " / " + max, 2500);
    }

    private void CycleProp(int propId, ref int currentVal, string label)
    {
        Ped ped = Game.Player.Character;
        int max = Function.Call<int>(Hash.GET_NUMBER_OF_PED_PROP_DRAWABLE_VARIATIONS, ped.Handle, propId);
        if (max <= 0)
        {
            ShowHint(label + ": недоступно для этого скина", 3000);
            return;
        }
        currentVal = (currentVal + 1) % max;
        Function.Call(Hash.SET_PED_PROP_INDEX, ped.Handle, propId, currentVal, 0, true);
        ShowHint(label + ": " + currentVal + " / " + max, 2500);
    }

    private void EnsureRelationshipGroups()
    {
        if (relGroupsInit) return;
        allyRelGroup = World.AddRelationshipGroup("SASNY_ALLY");
        enemyRelGroup = World.AddRelationshipGroup("SASNY_ENEMY");
        RelationshipGroup playerRelGroup = Game.Player.Character.RelationshipGroup;

        allyRelGroup.SetRelationshipBetweenGroups(playerRelGroup, Relationship.Companion, true);
        allyRelGroup.SetRelationshipBetweenGroups(allyRelGroup, Relationship.Companion, true);

        enemyRelGroup.SetRelationshipBetweenGroups(playerRelGroup, Relationship.Hate, true);
        enemyRelGroup.SetRelationshipBetweenGroups(allyRelGroup, Relationship.Hate, true);
        enemyRelGroup.SetRelationshipBetweenGroups(enemyRelGroup, Relationship.Companion, true);

        relGroupsInit = true;
    }

    private void SpawnCrowdPed(bool isAlly)
    {
        EnsureRelationshipGroups();

        // Безопасный лимит, чтобы движок GTA V не крашил при огромной толпе
        List<Ped> targetList = isAlly ? allies : enemies;
        if (targetList.Count >= MaxCrowdPerSide)
        {
            // Удаляем самого старого, чтобы не переполнить память игры
            Ped oldest = targetList[0];
            if (oldest != null && oldest.Exists()) oldest.Delete();
            targetList.RemoveAt(0);
        }

        Ped playerPed = Game.Player.Character;
        Model model = new Model(selectedCrowdModel);
        model.Request(2000);
        if (!model.IsLoaded)
        {
            ShowHint("Не удалось загрузить: " + selectedCrowdName, 3000);
            return;
        }

        float offsetX = (float)(crowdRng.NextDouble() * 5.0 - 2.5);
        float offsetY = (float)(crowdRng.NextDouble() * 5.0 - 2.5);
        Vector3 spawnPos = playerPed.Position + playerPed.ForwardVector * 4.0f + new Vector3(offsetX, offsetY, 0f);

        Ped npc = World.CreatePed(model, spawnPos);
        model.MarkAsNoLongerNeeded();

        if (npc == null) return;

        if (isAlly)
        {
            // В 3 раза больше HP (600 вместо 200) + броня
            npc.MaxHealth = 600;
            npc.Health = 600;
            npc.Armor = 100;
            npc.RelationshipGroup = allyRelGroup;

            // Профессиональный ИИ: уклонение, манёвры и прикрытие при стрельбе
            Function.Call(Hash.SET_PED_COMBAT_ABILITY, npc.Handle, 2);
            Function.Call(Hash.SET_PED_COMBAT_MOVEMENT, npc.Handle, 2);
            Function.Call(Hash.SET_PED_COMBAT_RANGE, npc.Handle, 2);
            Function.Call(Hash.SET_PED_FLEE_ATTRIBUTES, npc.Handle, 0, false);
            Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, npc.Handle, 0, true);  // Умеют уклоняться и занимать укрытия
            Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, npc.Handle, 46, true); // Всегда дерутся
            Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, npc.Handle, 5, true);  // Дерутся кулаками против вооружённых

            if (!selectedCrowdIsAnimal)
            {
                // По умолчанию без оружия — только кулаки! Пистолет достают ТОЛЬКО против огнестрела или машин
                npc.Weapons.RemoveAll();
                npc.Weapons.Give(WeaponHash.Unarmed, 1, true, true);
            }

            allies.Add(npc);
            ShowHint("Союзник заспавнен (600 HP): " + selectedCrowdName + " (" + allies.Count + "/" + MaxCrowdPerSide + ")", 3000);
        }
        else
        {
            // В 2 раза больше HP (400 вместо 200)
            npc.MaxHealth = 400;
            npc.Health = 400;
            npc.RelationshipGroup = enemyRelGroup;

            // Профессиональный ИИ: уклонение, манёвры, никогда не убегают
            Function.Call(Hash.SET_PED_COMBAT_ABILITY, npc.Handle, 2);
            Function.Call(Hash.SET_PED_COMBAT_MOVEMENT, npc.Handle, 2);
            Function.Call(Hash.SET_PED_COMBAT_RANGE, npc.Handle, 2);
            Function.Call(Hash.SET_PED_FLEE_ATTRIBUTES, npc.Handle, 0, false);
            Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, npc.Handle, 0, true);
            Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, npc.Handle, 46, true);
            Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, npc.Handle, 5, true);

            if (!selectedCrowdIsAnimal)
            {
                npc.Weapons.RemoveAll();
                npc.Weapons.Give(WeaponHash.Unarmed, 1, true, true);
            }
            Function.Call(Hash.SET_PED_KEEP_TASK, npc.Handle, true);
            Function.Call(Hash.TASK_COMBAT_PED, npc.Handle, playerPed.Handle, 0, 16);

            enemies.Add(npc);
            ShowHint("Враг заспавнен (400 HP): " + selectedCrowdName + " (" + enemies.Count + "/" + MaxCrowdPerSide + ")", 3000);
        }
    }

    private void ClearCrowd()
    {
        foreach (Ped p in allies)
        {
            if (p != null && p.Exists()) p.Delete();
        }
        allies.Clear();

        foreach (Ped p in enemies)
        {
            if (p != null && p.Exists()) p.Delete();
        }
        enemies.Clear();

        ShowHint("Вся толпа удалена!", 3000);
    }

    private void TeleportToWaypoint()
    {
        Blip wp = World.WaypointBlip;
        if (wp == null || !wp.Exists())
        {
            ShowHint("Сначала поставьте метку на карте!", 3000);
            return;
        }

        Vector3 pos = wp.Position;
        float groundZ = World.GetGroundHeight(new Vector2(pos.X, pos.Y));
        if (groundZ <= 0f) groundZ = 350f;

        Ped ped = Game.Player.Character;
        Entity target = ped.IsInVehicle() ? (Entity)ped.CurrentVehicle : (Entity)ped;
        target.Position = new Vector3(pos.X, pos.Y, groundZ + 1.5f);
        ShowHint("Телепорт на метку выполнен!", 3000);
    }

    private void SpawnVehicle(string modelName, string name)
    {
        Ped ped = Game.Player.Character;
        Model model = new Model(modelName);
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
        if (!scriptReady) return;

        if (e.KeyCode == Keys.F9)
        {
            menuOpen = !menuOpen;
            return;
        }

        // Клавиша O для Ragdoll
        if (e.KeyCode == Keys.O && ragdollMode)
        {
            Ped ped = Game.Player.Character;
            if (!ped.IsInVehicle() && !flyMode)
            {
                Function.Call(Hash.SET_PED_TO_RAGDOLL, ped.Handle, 4000, 4000, 0, true, true, false);
            }
        }

        // Клавиша I для Slow-Mo
        if (e.KeyCode == Keys.I && slowMoEnabled)
        {
            slowMoActive = !slowMoActive;
            Game.TimeScale = slowMoActive ? 0.25f : 1.0f;
            ShowHint(slowMoActive ? "Slow-Mo: ВКЛ" : "Slow-Mo: ВЫКЛ", 2000);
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
                pendingAction = items[selectedIndex].OnActivate;
            }
        }
        else if (e.KeyCode == Keys.Back || e.KeyCode == Keys.NumPad0)
        {
            GoBack();
        }
    }

    private void OnTick(object sender, EventArgs e)
    {
        if (!scriptReady)
        {
            if (Game.IsLoading || GTA.UI.Screen.IsFadingIn || GTA.UI.Screen.IsFadedOut)
                return;

            if (Game.Player == null || Game.Player.Character == null || !Game.Player.Character.Exists())
                return;

            if (readyCheckStart == 0)
            {
                readyCheckStart = Game.GameTime;
                return;
            }

            if (Game.GameTime - readyCheckStart < 3000)
                return;

            scriptReady = true;
            ShowHint("SASNY V1.4 загружен!\nНажмите [F9], чтобы открыть меню.", 7000);
        }

        if (pendingAction != null)
        {
            Action act = pendingAction;
            pendingAction = null;
            act();
        }

        UpdatePlayerFeatures();
        UpdateHulkFeatures();
        UpdateWeaponFeatures();
        UpdateVehicleFeatures();
        UpdateCrowdFeatures();
        UpdateMiscFeatures();

        if (menuOpen)
        {
            Game.DisableControlThisFrame(GTA.Control.Phone);
            DrawMenu();
        }

        DrawHint();
    }

    private void UpdatePlayerFeatures()
    {
        Ped ped = Game.Player.Character;

        if (godMode)
        {
            ped.IsInvincible = true;
            Function.Call(Hash.SET_PLAYER_INVINCIBLE, Game.Player.Handle, true);
            if (ped.Health < ped.MaxHealth) ped.Health = ped.MaxHealth;
        }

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

        if (neverWanted)
        {
            if (Game.Player.WantedLevel > 0) Game.Player.WantedLevel = 0;
            Game.MaxWantedLevel = 0;
            Function.Call(Hash.SET_POLICE_IGNORE_PLAYER, Game.Player.Handle, true);
        }

        if (flyMode)
        {
            ped.IsPositionFrozen = true;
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

    private void EnableHulkMode()
    {
        // Используем u_m_y_imporage (заменён на 3D-модель Халка в componentpeds_u_m_y.rpf)
        Model hulkModel = new Model("u_m_y_imporage");
        hulkModel.Request(2000);
        if (hulkModel.IsLoaded)
        {
            Game.Player.ChangeModel(hulkModel);
            hulkModel.MarkAsNoLongerNeeded();
        }

        Ped ped = Game.Player.Character;
        ped.IsInvincible = true;
        ped.Weapons.Select(WeaponHash.Unarmed);
        hulkHeldCar = null;
        hulkWasInAir = false;
        hulkWasJumping = false;

        ShowHint("РЕЖИМ ХАЛКА ВКЛЮЧЁН!\n[ПКМ] у машины — поднять | [ЛКМ] — швырнуть или супер-удар\nБег и прыжок — с тряской земли и ударной волной!", 10000);
    }

    private void DisableHulkMode()
    {
        if (hulkHeldCar != null && hulkHeldCar.Exists())
        {
            hulkHeldCar.Detach();
            hulkHeldCar.IsCollisionEnabled = true;
            hulkHeldCar = null;
        }

        Ped ped = Game.Player.Character;
        if (!godMode)
        {
            ped.IsInvincible = false;
            Function.Call(Hash.SET_PLAYER_INVINCIBLE, Game.Player.Handle, false);
        }
        Function.Call(Hash.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER, Game.Player.Handle, 1.0f);
        ShowHint("Режим Халка выключен.", 3000);
    }

    private void UpdateHulkFeatures()
    {
        if (!hulkMode) return;

        Ped ped = Game.Player.Character;
        if (ped.IsInVehicle()) return;

        // Бессмертие и супер-прыжок Халка
        ped.IsInvincible = true;
        Function.Call(Hash.SET_PLAYER_INVINCIBLE, Game.Player.Handle, true);
        Function.Call(Hash.SET_SUPER_JUMP_THIS_FRAME, Game.Player.Handle);

        // 1. Супер-бег Халка с тряской земли при каждом шаге
        Function.Call(Hash.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER, Game.Player.Handle, 1.49f);
        if (ped.IsSprinting && !ped.IsInAir)
        {
            Vector3 fwd = ped.ForwardVector;
            Vector3 vel = ped.Velocity;
            ped.Velocity = new Vector3(fwd.X * 18.0f, fwd.Y * 18.0f, vel.Z);

            if (Game.GameTime - hulkLastStepShake > 260)
            {
                hulkLastStepShake = Game.GameTime;
                GameplayCamera.Shake(CameraShake.SmallExplosion, 0.25f);
                // След / трещина на асфальте под ногами Халка при беге
                Vector3 footPos = ped.Position - new Vector3(0f, 0f, 0.95f);
                Function.Call(Hash.ADD_DECAL, 1010, footPos.X, footPos.Y, footPos.Z, 0f, 0f, -1f, 0f, 1f, 0f, 1.4f, 1.4f, 0.2f, 0.2f, 0.2f, 0.85f, 15.0f, false, false, true);
            }
        }

        // 2. Супер-прыжок и ударное приземление (Hulk Smash!)
        bool jumping = Function.Call<bool>(Hash.IS_PED_JUMPING, ped.Handle);
        if (jumping && !hulkWasJumping)
        {
            Vector3 vel = ped.Velocity;
            ped.Velocity = new Vector3(vel.X * 1.4f, vel.Y * 1.4f, vel.Z + 20.0f);
        }
        hulkWasJumping = jumping;

        if (ped.IsInAir)
        {
            hulkWasInAir = true;
        }
        else if (hulkWasInAir)
        {
            // Приземлился! Землетрясение + огромная трещина/воронка на асфальте + разброс всех машин и людей вокруг!
            hulkWasInAir = false;
            GameplayCamera.Shake(CameraShake.LargeExplosion, 1.25f);

            Vector3 landPos = ped.Position;
            Vector3 groundPos = landPos - new Vector3(0f, 0f, 0.95f);
            Function.Call(Hash.ADD_DECAL, 1010, groundPos.X, groundPos.Y, groundPos.Z, 0f, 0f, -1f, 0f, 1f, 0f, 5.5f, 5.5f, 0.15f, 0.15f, 0.15f, 1.0f, 30.0f, false, false, true);
            Function.Call(Hash.ADD_EXPLOSION, landPos.X, landPos.Y, landPos.Z - 0.5f, 29, 0.0f, true, false, 1.0f);
            foreach (Ped p in World.GetNearbyPeds(ped, 18f))
            {
                if (p == null || !p.Exists() || p == ped || allies.Contains(p)) continue;
                Vector3 dir = p.Position - landPos;
                dir.Z = 0f;
                if (dir.Length() > 0.1f) dir.Normalize();
                Function.Call(Hash.SET_PED_TO_RAGDOLL, p.Handle, 3000, 3000, 0, true, true, false);
                p.Velocity = dir * 26.0f + Vector3.WorldUp * 12.0f;
            }

            foreach (Vehicle v in World.GetNearbyVehicles(ped, 18f))
            {
                if (v == null || !v.Exists() || v == hulkHeldCar) continue;
                Vector3 dir = v.Position - landPos;
                dir.Z = 0f;
                if (dir.Length() > 0.1f) dir.Normalize();
                v.Velocity = dir * 24.0f + Vector3.WorldUp * 11.0f;
            }
        }

        // 3. Поднять машину на ПКМ и швырнуть на ЛКМ
        if (hulkHeldCar != null)
        {
            if (!hulkHeldCar.Exists())
            {
                hulkHeldCar = null;
            }
            else if (Game.IsControlJustPressed(GTA.Control.Attack))
            {
                // Бросаем машину вперёд по направлению камеры!
                Vehicle thrown = hulkHeldCar;
                hulkHeldCar = null;
                thrown.Detach();
                thrown.IsCollisionEnabled = true;
                thrown.Velocity = GameplayCamera.Direction * 55.0f + Vector3.WorldUp * 10.0f;
                GameplayCamera.Shake(CameraShake.MediumExplosion, 0.8f);
                hulkLastPunchTime = Game.GameTime;
                return;
            }
        }
        else
        {
            // ПКМ рядом с машиной -> Халк поднимает её над головой!
            if (Game.IsControlJustPressed(GTA.Control.Aim))
            {
                Vehicle closest = null;
                float bestDist = 5.5f;
                foreach (Vehicle v in World.GetNearbyVehicles(ped, 6.0f))
                {
                    if (v == null || !v.Exists()) continue;
                    float d = v.Position.DistanceTo(ped.Position);
                    if (d < bestDist)
                    {
                        bestDist = d;
                        closest = v;
                    }
                }

                if (closest != null)
                {
                    hulkHeldCar = closest;
                    hulkHeldCar.IsCollisionEnabled = false;
                    Function.Call(Hash.ATTACH_ENTITY_TO_ENTITY, hulkHeldCar.Handle, ped.Handle, 0, 0f, 0.5f, 2.5f, 0f, 0f, 0f, false, false, false, false, 2, true);
                    ShowHint("Машина поднята! Нажмите [ЛКМ], чтобы швырнуть её!", 4000);
                    return;
                }
            }

            // 4. Супер-удар Халка (ЛКМ) — отбрасывает людей и машины!
            if (Game.IsControlJustPressed(GTA.Control.Attack) && Game.GameTime - hulkLastPunchTime > 350)
            {
                hulkLastPunchTime = Game.GameTime;
                Vector3 punchCenter = ped.Position + ped.ForwardVector * 2.5f;
                bool hitSomething = false;

                foreach (Ped p in World.GetNearbyPeds(ped, 5.5f))
                {
                    if (p == null || !p.Exists() || p == ped || allies.Contains(p)) continue;
                    if (p.Position.DistanceTo(punchCenter) < 3.5f)
                    {
                        Function.Call(Hash.SET_PED_TO_RAGDOLL, p.Handle, 3500, 3500, 0, true, true, false);
                        p.Velocity = ped.ForwardVector * 40.0f + Vector3.WorldUp * 14.0f;
                        hitSomething = true;
                    }
                }

                foreach (Vehicle v in World.GetNearbyVehicles(ped, 6.5f))
                {
                    if (v == null || !v.Exists()) continue;
                    if (v.Position.DistanceTo(punchCenter) < 4.5f)
                    {
                        v.Velocity = ped.ForwardVector * 38.0f + Vector3.WorldUp * 12.0f;
                        hitSomething = true;
                    }
                }

                if (hitSomething)
                {
                    GameplayCamera.Shake(CameraShake.MediumExplosion, 0.65f);
                }
            }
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

        if (carFly)
        {
            if (Game.IsKeyPressed(Keys.Space))
            {
                Vector3 vel = veh.Velocity;
                float targetZ = Math.Min(vel.Z + 1.2f, 22.0f);
                veh.Velocity = new Vector3(vel.X, vel.Y, targetZ);
            }
        }

        if (carTurbo)
        {
            if (Game.IsKeyPressed(Keys.ShiftKey) || Game.IsKeyPressed(Keys.LShiftKey))
            {
                Vector3 vel = veh.Velocity;
                if (vel.Length() < 95f)
                {
                    veh.Velocity = vel + veh.ForwardVector * 1.45f;
                }
                Function.Call(Hash.ANIMPOSTFX_PLAY, "RaceTurbo", 0, false);
            }
        }

        if (carGodMode)
        {
            veh.IsInvincible = true;
            veh.CanBeVisiblyDamaged = false;
            Function.Call(Hash.SET_ENTITY_PROOFS, veh.Handle, true, true, true, true, true, true, true, true);
            veh.EngineHealth = 1000f;
            veh.BodyHealth = 1000f;
            veh.PetrolTankHealth = 1000f;
        }

        if (rainbowCar)
        {
            rainbowHue += 1.5f;
            if (rainbowHue >= 360f) rainbowHue = 0f;
            Color c = HsvToRgb(rainbowHue, 1.0f, 1.0f);
            Function.Call(Hash.SET_VEHICLE_CUSTOM_PRIMARY_COLOUR, veh.Handle, c.R, c.G, c.B);
            Function.Call(Hash.SET_VEHICLE_CUSTOM_SECONDARY_COLOUR, veh.Handle, c.R, c.G, c.B);
        }
    }

    private int lastCrowdAiTick = 0;

    private bool IsMeleeOrUnarmed(Ped p)
    {
        if (p == null || !p.Exists()) return true;
        WeaponHash w = p.Weapons.Current.Hash;
        return w == WeaponHash.Unarmed || w == WeaponHash.Knife || w == WeaponHash.Nightstick ||
               w == WeaponHash.Hammer || w == WeaponHash.Bat || w == WeaponHash.Crowbar ||
               w == WeaponHash.GolfClub || w == WeaponHash.Bottle || w == WeaponHash.Dagger ||
               w == WeaponHash.Hatchet || w == WeaponHash.KnuckleDuster || w == WeaponHash.Machete ||
               w == WeaponHash.Flashlight;
    }

    private int lastVehScanTick = 0;

    private VehicleSeat GetFreePassengerSeat(Vehicle veh)
    {
        VehicleSeat[] seats = new VehicleSeat[]
        {
            VehicleSeat.Passenger,
            VehicleSeat.LeftRear,
            VehicleSeat.RightRear,
            VehicleSeat.ExtraSeat1,
            VehicleSeat.ExtraSeat2
        };
        foreach (VehicleSeat s in seats)
        {
            if (veh.IsSeatFree(s)) return s;
        }
        return VehicleSeat.None;
    }

    private void UpdateCrowdFeatures()
    {
        Ped playerPed = Game.Player.Character;
        Vector3 playerPos = playerPed.Position;
        bool runFastScan = (Game.GameTime - lastVehScanTick > 150);
        if (runFastScan) lastVehScanTick = Game.GameTime;

        bool runAiScan = (Game.GameTime - lastCrowdAiTick > 900);
        if (runAiScan) lastCrowdAiTick = Game.GameTime;

        Ped attackerPed = null;
        bool attackerUsesGun = false;
        Vehicle offendingVeh = null;

        // 1. Быстрая проверка столкновений с транспортом (работает даже с Бессмертием!)
        if (runFastScan && allies.Count > 0)
        {
            Vehicle[] nearbyVehs = World.GetNearbyVehicles(playerPed, 40f);
            foreach (Vehicle v in nearbyVehs)
            {
                if (v == null || !v.Exists()) continue;
                if (playerPed.IsInVehicle() && playerPed.CurrentVehicle == v) continue;
                if (v.Driver != null && allies.Contains(v.Driver)) continue;

                bool hitSomeone =
                    Function.Call<bool>(Hash.HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY, playerPed.Handle, v.Handle, true) ||
                    (!playerPed.IsInVehicle() && v.Speed > 2.0f && Function.Call<bool>(Hash.IS_ENTITY_TOUCHING_ENTITY, playerPed.Handle, v.Handle));

                if (hitSomeone)
                {
                    Function.Call(Hash.CLEAR_ENTITY_LAST_DAMAGE_ENTITY, playerPed.Handle);
                }
                else
                {
                    foreach (Ped a in allies)
                    {
                        if (a != null && a.Exists() && !a.IsDead && !a.IsInVehicle() &&
                            (Function.Call<bool>(Hash.HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY, a.Handle, v.Handle, true) ||
                             (v.Speed > 2.0f && Function.Call<bool>(Hash.IS_ENTITY_TOUCHING_ENTITY, a.Handle, v.Handle))))
                        {
                            Function.Call(Hash.CLEAR_ENTITY_LAST_DAMAGE_ENTITY, a.Handle);
                            hitSomeone = true;
                            break;
                        }
                    }
                }

                if (hitSomeone)
                {
                    offendingVeh = v;
                    break;
                }
            }
        }

        // 2. Проверяем урон от NPC (по игроку ИЛИ по любому союзнику) + строго определяем кулак vs огнестрел
        if (runAiScan && allies.Count > 0 && offendingVeh == null)
        {
            Ped[] nearbyPeds = World.GetNearbyPeds(playerPed, 45f);
            foreach (Ped p in nearbyPeds)
            {
                if (p == null || !p.Exists() || p.IsDead || p == playerPed) continue;
                if (allies.Contains(p)) continue;

                bool attackedGroup = Function.Call<bool>(Hash.HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY, playerPed.Handle, p.Handle, true);
                if (attackedGroup)
                {
                    Function.Call(Hash.CLEAR_ENTITY_LAST_DAMAGE_ENTITY, playerPed.Handle);
                }
                else
                {
                    foreach (Ped a in allies)
                    {
                        if (a != null && a.Exists() && !a.IsDead &&
                            Function.Call<bool>(Hash.HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY, a.Handle, p.Handle, true))
                        {
                            Function.Call(Hash.CLEAR_ENTITY_LAST_DAMAGE_ENTITY, a.Handle);
                            attackedGroup = true;
                            break;
                        }
                    }
                }

                if (attackedGroup)
                {
                    attackerPed = p;
                    attackerUsesGun = !IsMeleeOrUnarmed(p);
                    break;
                }
            }
        }

        bool playerInCar = playerPed.IsInVehicle();
        Vehicle playerVeh = playerInCar ? playerPed.CurrentVehicle : null;

        // Обновляем союзников
        for (int i = allies.Count - 1; i >= 0; i--)
        {
            Ped ally = allies[i];
            if (ally == null || !ally.Exists())
            {
                allies.RemoveAt(i);
                continue;
            }

            if (ally.IsDead)
            {
                ally.MarkAsNoLongerNeeded();
                allies.RemoveAt(i);
                continue;
            }

            // А) Реакция на транспорт, сбивший игрока или союзника -> огонь по машине!
            if (offendingVeh != null)
            {
                if (ally.IsHuman)
                {
                    ally.Weapons.Give(WeaponHash.Pistol, 999, true, true);
                    ally.Weapons.Select(WeaponHash.Pistol);
                }
                Ped driver = offendingVeh.Driver;
                if (driver != null && driver.Exists() && !driver.IsDead && driver != playerPed)
                {
                    Function.Call(Hash.TASK_COMBAT_PED, ally.Handle, driver.Handle, 0, 16);
                }
                else
                {
                    Function.Call(Hash.TASK_SHOOT_AT_ENTITY, ally.Handle, offendingVeh.Handle, 6000, Game.GenerateHash("FIRING_PATTERN_FULL_AUTO"));
                }
                continue;
            }

            // Б) Реакция на обидчика: СТРОГО кулак на кулак, огнестрел на огнестрел!
            if (attackerPed != null)
            {
                if (ally.IsHuman)
                {
                    if (attackerUsesGun)
                    {
                        ally.Weapons.Give(WeaponHash.Pistol, 999, true, true);
                        ally.Weapons.Select(WeaponHash.Pistol);
                    }
                    else
                    {
                        ally.Weapons.RemoveAll();
                        ally.Weapons.Give(WeaponHash.Unarmed, 1, true, true);
                    }
                }

                if (!ally.IsInCombat || ally.CombatTarget != attackerPed)
                {
                    Function.Call(Hash.TASK_COMBAT_PED, ally.Handle, attackerPed.Handle, 0, 16);
                }
                continue;
            }

            // В) Если союзник уже в бою — следим, чтобы против безоружного он не доставал пистолет
            if (ally.IsInCombat)
            {
                if (ally.IsHuman && ally.CombatTarget != null && ally.CombatTarget.Exists() && IsMeleeOrUnarmed(ally.CombatTarget))
                {
                    if (!IsMeleeOrUnarmed(ally))
                    {
                        ally.Weapons.RemoveAll();
                        ally.Weapons.Give(WeaponHash.Unarmed, 1, true, true);
                    }
                }
                Function.Call(Hash.SET_PED_MOVE_RATE_OVERRIDE, ally.Handle, 1.0f);
                continue;
            }

            // Вне боя убираем пистолет, чтобы случайно не стреляли по кулачным врагам
            if (runAiScan && ally.IsHuman && !IsMeleeOrUnarmed(ally))
            {
                ally.Weapons.RemoveAll();
                ally.Weapons.Give(WeaponHash.Unarmed, 1, true, true);
            }

            // Г) Если игрок сел в машину — союзники садятся с ним или берут соседнюю машину и едут следом!
            if (playerInCar && playerVeh != null && playerVeh.Exists())
            {
                float distToCar = ally.Position.DistanceTo(playerPos);

                if (ally.IsInVehicle())
                {
                    if (ally.CurrentVehicle != playerVeh)
                    {
                        // Союзник в своей машине сопровождения — если сильно отстал/застрял (>90м), телепортируем аккуратно позади игрока
                        if (distToCar > 90f)
                        {
                            Vector3 behind = playerVeh.Position - playerVeh.ForwardVector * 12f;
                            ally.CurrentVehicle.Position = behind;
                            ally.CurrentVehicle.Heading = playerVeh.Heading;
                            ally.CurrentVehicle.Velocity = playerVeh.Velocity * 0.6f;
                        }
                        else if (runAiScan)
                        {
                            Function.Call(Hash.TASK_VEHICLE_ESCORT, ally.Handle, ally.CurrentVehicle.Handle, playerVeh.Handle, -1, 45.0f, 786468, 10.0f, 15, 25.0f);
                        }
                    }
                    continue;
                }

                // Союзник пешком, а игрок в машине
                VehicleSeat freeSeat = GetFreePassengerSeat(playerVeh);
                if (freeSeat != VehicleSeat.None)
                {
                    if (distToCar > 25f)
                    {
                        // Игрок уже поехал — сажаем союзника на свободное место
                        ally.SetIntoVehicle(playerVeh, freeSeat);
                    }
                    else if (runAiScan)
                    {
                        Function.Call(Hash.TASK_ENTER_VEHICLE, ally.Handle, playerVeh.Handle, 10000, (int)freeSeat, 2.5f, 1, 0);
                    }
                }
                else
                {
                    // В машине игрока нет мест — берём ближайшую свободную машину и едем следом!
                    if (runAiScan)
                    {
                        Vehicle escortVeh = null;
                        Vehicle[] nearCars = World.GetNearbyVehicles(ally, 35f);
                        foreach (Vehicle c in nearCars)
                        {
                            if (c != null && c.Exists() && c != playerVeh && c.IsSeatFree(VehicleSeat.Driver))
                            {
                                escortVeh = c;
                                break;
                            }
                        }

                        if (escortVeh != null)
                        {
                            if (distToCar > 35f)
                            {
                                ally.SetIntoVehicle(escortVeh, VehicleSeat.Driver);
                            }
                            else
                            {
                                Function.Call(Hash.TASK_ENTER_VEHICLE, ally.Handle, escortVeh.Handle, 10000, (int)VehicleSeat.Driver, 2.5f, 1, 0);
                            }
                        }
                        else if (distToCar > 55f)
                        {
                            // Если рядом машин нет и союзник отстал — телепортируем поближе к игроку
                            ally.Position = playerPos - playerVeh.ForwardVector * 8f;
                        }
                    }
                }
                continue;
            }
            else
            {
                // Игрок вышел из машины — союзники тоже выходят
                if (ally.IsInVehicle() && runAiScan)
                {
                    Function.Call(Hash.TASK_LEAVE_VEHICLE, ally.Handle, ally.CurrentVehicle.Handle, 0);
                    continue;
                }
            }

            // Д) Живое, свободное поведение пешком (до 40м от игрока: круг защиты, прогулка, иногда шутливый толчок/поездка)
            float dist = ally.Position.DistanceTo(playerPos);
            if (dist > 48f)
            {
                Function.Call(Hash.SET_PED_MOVE_RATE_OVERRIDE, ally.Handle, 10.0f);
                Vector3 dir = playerPos - ally.Position;
                dir.Z = 0f;
                if (dir.Length() > 0.1f)
                {
                    dir.Normalize();
                    Vector3 curVel = ally.Velocity;
                    ally.Velocity = new Vector3(dir.X * 26.0f, dir.Y * 26.0f, curVel.Z);
                }
            }
            else if (runAiScan && !ally.IsWalking && !ally.IsRunning)
            {
                Function.Call(Hash.SET_PED_MOVE_RATE_OVERRIDE, ally.Handle, 1.0f);
                int mood = crowdRng.Next(0, 100);
                if (mood < 35)
                {
                    // Встают защитным кругом вокруг игрока (радиус ~6-9м)
                    double angle = (i * (Math.PI * 2.0 / Math.Max(1, allies.Count))) + (crowdRng.NextDouble() * 0.4);
                    Vector3 guardPos = playerPos + new Vector3((float)Math.Cos(angle) * 7.5f, (float)Math.Sin(angle) * 7.5f, 0f);
                    Function.Call(Hash.TASK_GO_STRAIGHT_TO_COORD, ally.Handle, guardPos.X, guardPos.Y, guardPos.Z, 1.4f, 6000, 0f, 1.0f);
                }
                else if (mood < 88)
                {
                    // Свободно гуляют в радиусе до 35м от игрока
                    float rx = (float)(crowdRng.NextDouble() * 64.0 - 32.0);
                    float ry = (float)(crowdRng.NextDouble() * 64.0 - 32.0);
                    Vector3 roamTarget = playerPos + new Vector3(rx, ry, 0f);
                    Function.Call(Hash.TASK_GO_STRAIGHT_TO_COORD, ally.Handle, roamTarget.X, roamTarget.Y, roamTarget.Z, 1.1f, 8000, 0f, 1.0f);
                }
                else
                {
                    // Редко — для живости могут в шутку толкнуть/ударить случайного прохожего рядом
                    Ped[] passers = World.GetNearbyPeds(ally, 12f);
                    foreach (Ped p in passers)
                    {
                        if (p != null && p.Exists() && !p.IsDead && p != playerPed && !allies.Contains(p) && !p.IsInVehicle())
                        {
                            Function.Call(Hash.TASK_COMBAT_PED, ally.Handle, p.Handle, 0, 16);
                            break;
                        }
                    }
                }
            }
        }

        // Чистим мёртвых врагов (освобождаем память игры!) и следим, чтобы живые нападали
        for (int i = enemies.Count - 1; i >= 0; i--)
        {
            Ped enemy = enemies[i];
            if (enemy == null || !enemy.Exists())
            {
                enemies.RemoveAt(i);
                continue;
            }

            if (enemy.IsDead)
            {
                enemy.MarkAsNoLongerNeeded();
                enemies.RemoveAt(i);
                continue;
            }

            if (!enemy.IsInCombat && !enemy.IsRagdoll)
            {
                Function.Call(Hash.TASK_COMBAT_PED, enemy.Handle, playerPed.Handle, 0, 16);
            }
        }
    }

    private void UpdateMiscFeatures()
    {
        if (revealMap)
        {
            Function.Call((Hash)0x4B8F743A4A6D2FF8, true); // SET_MINIMAP_HIDE_FOW
        }

        if (chaosMode && Game.GameTime - lastChaosTick > 1500)
        {
            lastChaosTick = Game.GameTime;
            Ped playerPed = Game.Player.Character;
            Ped[] nearbyPeds = World.GetNearbyPeds(playerPed, 65f);
            foreach (Ped p in nearbyPeds)
            {
                if (p == null || !p.Exists() || p.IsDead || p == playerPed) continue;
                if (allies.Contains(p)) continue;

                Function.Call(Hash.SET_PED_FLEE_ATTRIBUTES, p.Handle, 0, false);
                Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, p.Handle, 46, true);
                Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, p.Handle, 5, true);

                if (p.IsInVehicle())
                {
                    Function.Call(Hash.SET_DRIVE_TASK_CRUISE_SPEED, p.Handle, 55.0f);
                    Function.Call(Hash.SET_DRIVE_TASK_DRIVING_STYLE, p.Handle, 786988);
                }
                else if (!p.IsInCombat)
                {
                    Function.Call(Hash.TASK_COMBAT_HATED_TARGETS_AROUND_PED, p.Handle, 50.0f, 0);
                }
            }
        }
        UpdateSpaceFeatures();
    }

    private void UpdateSpaceFeatures()
    {
        if (!spaceMode) return;

        Ped playerPed = Game.Player.Character;

        // Автоматический плавный выход в космос при взлёте >= 1500м
        if (!inSpace && playerPed.Position.Z >= 1500f)
        {
            EnterSpace();
            return;
        }

        if (!inSpace) return;

        // Держим глубокую ночь и отключаем все огни города
        Function.Call(Hash.SET_CLOCK_TIME, 0, 0, 0);
        Function.Call(Hash.SET_ARTIFICIAL_LIGHTS_STATE, true);

        // Правильная гравитация:
        // На планетах (Луна / Марс) — планетная гравитация (уровень 1, можно ходить и стреляться)
        // В открытом космосе между планетами — невесомость (уровень 3)
        float distToMoon = playerPed.Position.DistanceTo(moonPlanetPos);
        float distToMars = playerPed.Position.DistanceTo(marsPlanetPos);
        if (distToMoon < 48f || distToMars < 48f)
        {
            Function.Call(Hash.SET_GRAVITY_LEVEL, 1);
        }
        else
        {
            Function.Call(Hash.SET_GRAVITY_LEVEL, 3);
        }

        // Аккуратный ориентир Земли (синее свечение вдалеке, без слепящих "светильников")
        World.DrawMarker(MarkerType.DebugSphere, earthPlanetPos, Vector3.Zero, Vector3.Zero, new Vector3(32f, 32f, 32f), Color.FromArgb(110, 20, 100, 220));

        // Если игрок подлетел и коснулся Земли (после 5 сек защиты после входа) — плавный возврат обратно в Лос-Сантос!
        if (Game.GameTime - spaceEnterTime > 5000 &&
            (playerPed.Position.DistanceTo(earthPlanetPos) < 35f || playerPed.Position.Z < 1200f))
        {
            ExitSpaceToEarth();
            return;
        }

        // Логика людей на Луне: ходят естественно, вступают в перестрелку ТОЛЬКО если игрок их атакует!
        if (distToMoon < 65f)
        {
            for (int i = spaceHumans.Count - 1; i >= 0; i--)
            {
                Ped human = spaceHumans[i];
                if (human == null || !human.Exists())
                {
                    spaceHumans.RemoveAt(i);
                    continue;
                }
                if (human.IsDead)
                {
                    human.MarkAsNoLongerNeeded();
                    spaceHumans.RemoveAt(i);
                    continue;
                }

                // Проверяем, атаковал ли игрок кого-то из людей на Луне
                if (!spaceHumansHostile)
                {
                    if (Function.Call<bool>(Hash.HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY, human.Handle, playerPed.Handle, true) ||
                        (playerPed.IsShooting && human.Position.DistanceTo(playerPed.Position) < 35f))
                    {
                        spaceHumansHostile = true;
                        ShowHint("Люди на Луне вступили с вами в перестрелку!", 5000);
                    }
                }

                if (spaceHumansHostile)
                {
                    if (!human.IsInCombat && !human.IsRagdoll)
                    {
                        Function.Call(Hash.TASK_COMBAT_PED, human.Handle, playerPed.Handle, 0, 16);
                    }
                }
                else
                {
                    // Спокойно и естественно ходят по поверхности Луны
                    if (!human.IsWalking && !human.IsRunning)
                    {
                        float rx = (float)(crowdRng.NextDouble() * 24.0 - 12.0);
                        float ry = (float)(crowdRng.NextDouble() * 24.0 - 12.0);
                        Vector3 walkPos = moonPlanetPos + new Vector3(rx, ry, 0.5f);
                        Function.Call(Hash.TASK_GO_STRAIGHT_TO_COORD, human.Handle, walkPos.X, walkPos.Y, walkPos.Z, 1.0f, 6000, 0f, 1.0f);
                    }
                }
            }
        }
    }

    private void EnterSpace()
    {
        Ped playerPed = Game.Player.Character;
        savedEarthPos = new Vector3(playerPed.Position.X, playerPed.Position.Y, 350f);

        GTA.UI.Screen.FadeOut(700);
        Script.Wait(750);

        CleanupSpace();
        inSpace = true;
        spaceEnterTime = Game.GameTime;
        spaceHumansHostile = false;

        // Глубокий космос: ночь, отключены все фонари/огни города, тёмный фильтр неба
        Function.Call(Hash.SET_CLOCK_TIME, 0, 0, 0);
        Function.Call(Hash.SET_ARTIFICIAL_LIGHTS_STATE, true);
        Function.Call(Hash.CLEAR_OVERRIDE_WEATHER);
        Function.Call(Hash.SET_WEATHER_TYPE_NOW_PERSIST, "CLEAR");
        Function.Call(Hash.SET_TIMECYCLE_MODIFIER, "MP_arena_theme_night");
        Function.Call(Hash.SET_GRAVITY_LEVEL, 3);

        // Строим стартовую платформу под игроком + каменистые поверхности Луны и Марса
        BuildPlanetSurface(spaceSpawnPos - new Vector3(0f, 0f, 2f), "prop_rock_4_c");
        BuildPlanetSurface(moonPlanetPos, "prop_rock_4_big");
        BuildPlanetSurface(marsPlanetPos, "prop_rock_4_c");

        // Спавним людей на Луне (ведут себя естественно, с оружием, отвечают на атаку игрока)
        EnsureRelationshipGroups();
        string[] humanModels = new string[] { "s_m_y_marine_01", "s_m_m_movspace_01", "s_m_y_swat_01" };
        for (int i = 0; i < 8; i++)
        {
            Model m = new Model(humanModels[i % humanModels.Length]);
            m.Request(1500);
            if (!m.IsLoaded) continue;

            float angle = (float)(i * (Math.PI * 2.0 / 8.0));
            Vector3 hPos = moonPlanetPos + new Vector3((float)Math.Cos(angle) * 14f, (float)Math.Sin(angle) * 14f, 1.5f);
            Ped human = World.CreatePed(m, hPos);
            m.MarkAsNoLongerNeeded();

            if (human != null)
            {
                human.MaxHealth = 300;
                human.Health = 300;
                Function.Call(Hash.SET_PED_COMBAT_ABILITY, human.Handle, 2);
                Function.Call(Hash.SET_PED_COMBAT_MOVEMENT, human.Handle, 2);
                Function.Call(Hash.SET_PED_FLEE_ATTRIBUTES, human.Handle, 0, false);
                Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, human.Handle, 0, true);
                Function.Call(Hash.SET_PED_COMBAT_ATTRIBUTES, human.Handle, 46, true);
                human.Weapons.Give(i % 2 == 0 ? WeaponHash.CarbineRifle : WeaponHash.AssaultRifle, 999, true, true);

                spaceHumans.Add(human);
            }
        }

        // Переносим игрока в глубокий космос над океаном (город полностью скрыт)
        Entity target = playerPed.IsInVehicle() ? (Entity)playerPed.CurrentVehicle : (Entity)playerPed;
        target.Position = spaceSpawnPos;
        target.Velocity = Vector3.Zero;

        GTA.UI.Screen.FadeIn(700);
        ShowHint("ВЫ В ОТКРЫТОМ КОСМОСЕ!\nСлева — ЛУНА (Люди) | Справа — МАРС (Пустая)\nСзади — ЗЕМЛЯ (коснитесь для возврата)", 10000);
    }

    private void BuildPlanetSurface(Vector3 center, string rockModelName)
    {
        // Основная ровная поверхность для ходьбы и посадки
        Model platModel = new Model("stt_prop_stunt_landing_zone_01");
        platModel.Request(1500);
        if (platModel.IsLoaded)
        {
            Prop p = World.CreateProp(platModel, center - new Vector3(0f, 0f, 1.0f), false, false);
            if (p != null)
            {
                p.IsPositionFrozen = true;
                spaceProps.Add(p);
            }
            platModel.MarkAsNoLongerNeeded();
        }

        // Каменистый рельеф вокруг поверхности, чтобы выглядело как настоящая планета
        Model rockModel = new Model(rockModelName);
        rockModel.Request(1500);
        if (rockModel.IsLoaded)
        {
            for (int i = 0; i < 6; i++)
            {
                float angle = (float)(i * (Math.PI * 2.0 / 6.0));
                Vector3 rPos = center + new Vector3((float)Math.Cos(angle) * 22f, (float)Math.Sin(angle) * 22f, -3.5f);
                Prop rock = World.CreateProp(rockModel, rPos, false, false);
                if (rock != null)
                {
                    rock.IsPositionFrozen = true;
                    spaceProps.Add(rock);
                }
            }
            rockModel.MarkAsNoLongerNeeded();
        }
    }

    private void ExitSpaceToEarth()
    {
        GTA.UI.Screen.FadeOut(700);
        Script.Wait(750);

        CleanupSpace();
        inSpace = false;
        spaceHumansHostile = false;

        // Возвращаем обычную гравитацию, свет города и дневную погоду
        Function.Call(Hash.SET_GRAVITY_LEVEL, 0);
        Function.Call(Hash.SET_ARTIFICIAL_LIGHTS_STATE, false);
        Function.Call(Hash.CLEAR_TIMECYCLE_MODIFIER);
        Function.Call(Hash.SET_CLOCK_TIME, 12, 0, 0);
        Function.Call(Hash.SET_WEATHER_TYPE_NOW_PERSIST, "EXTRASUNNY");

        Ped playerPed = Game.Player.Character;
        float groundZ = World.GetGroundHeight(new Vector2(savedEarthPos.X, savedEarthPos.Y));
        if (groundZ <= 0f) groundZ = 35f;

        Entity target = playerPed.IsInVehicle() ? (Entity)playerPed.CurrentVehicle : (Entity)playerPed;
        target.Position = new Vector3(savedEarthPos.X, savedEarthPos.Y, groundZ + 2.0f);
        target.Velocity = Vector3.Zero;

        GTA.UI.Screen.FadeIn(700);
        ShowHint("Вы вернулись на Землю (Лос-Сантос)!", 5000);
    }

    private void CleanupSpace()
    {
        foreach (Prop p in spaceProps)
        {
            if (p != null && p.Exists()) p.Delete();
        }
        spaceProps.Clear();

        foreach (Ped h in spaceHumans)
        {
            if (h != null && h.Exists()) h.Delete();
        }
        spaceHumans.Clear();
    }

    private void DrawMenu()
    {
        var items = GetCurrentItems();
        int visibleCount = Math.Min(items.Count, MaxVisibleItems);

        float x = 22f;
        float y = 22f;
        float width = 325f;
        float headerHeight = 52f;
        float subHeaderHeight = 26f;
        float itemHeight = 30f;
        float footerHeight = 24f;

        double pulse = (Math.Sin(Game.GameTime / 220.0) + 1.0) * 0.5;
        int glowAlpha = (int)(120 + pulse * 135);

        new ContainerElement(
            new PointF(x - 2f, y - 2f),
            new SizeF(width + 4f, headerHeight + 4f),
            Color.FromArgb(glowAlpha, 0, 220, 255)
        ).Draw();

        new ContainerElement(
            new PointF(x, y),
            new SizeF(width, headerHeight),
            Color.FromArgb(240, 14, 18, 28)
        ).Draw();

        Color glowTextColor = Color.FromArgb((int)(90 + pulse * 100), 0, 235, 255);
        new TextElement(
            "SASNY V1.4",
            new PointF(x + width / 2f + 2f, y + 8f),
            0.78f,
            glowTextColor,
            GTA.UI.Font.ChaletComprimeCologne,
            Alignment.Center
        ).Draw();

        Color mainTitleColor = Color.FromArgb(255, (int)(180 + pulse * 75), 255, 255);
        new TextElement(
            "SASNY V1.4",
            new PointF(x + width / 2f, y + 6f),
            0.78f,
            mainTitleColor,
            GTA.UI.Font.ChaletComprimeCologne,
            Alignment.Center
        ).Draw();

        float subY = y + headerHeight;
        new ContainerElement(
            new PointF(x, subY),
            new SizeF(width, subHeaderHeight),
            Color.FromArgb(230, 22, 28, 42)
        ).Draw();

        new TextElement(
            GetCurrentMenuTitle() + " (" + (selectedIndex + 1) + "/" + items.Count + ")",
            new PointF(x + 12f, subY + 4f),
            0.34f,
            Color.FromArgb(255, 0, 210, 255),
            GTA.UI.Font.ChaletLondon,
            Alignment.Left
        ).Draw();

        float listY = subY + subHeaderHeight;
        for (int i = 0; i < visibleCount; i++)
        {
            int idx = scrollOffset + i;
            if (idx >= items.Count) break;

            MenuItem item = items[idx];
            bool isSelected = (idx == selectedIndex);
            float iy = listY + i * itemHeight;

            Color bgColor = isSelected
                ? Color.FromArgb(235, 35, 110, 160)
                : Color.FromArgb(215, 16, 18, 24);

            new ContainerElement(
                new PointF(x, iy),
                new SizeF(width, itemHeight),
                bgColor
            ).Draw();

            if (isSelected)
            {
                new ContainerElement(
                    new PointF(x, iy),
                    new SizeF(4f, itemHeight),
                    Color.FromArgb(255, 0, 235, 255)
                ).Draw();
            }

            Color textColor = isSelected ? Color.White : Color.FromArgb(230, 220, 225, 235);
            new TextElement(
                item.Label,
                new PointF(x + 12f, iy + 5f),
                0.35f,
                textColor,
                GTA.UI.Font.ChaletLondon,
                Alignment.Left
            ).Draw();

            if (item.IsToggle && item.GetState != null)
            {
                bool active = item.GetState();
                int blinkAlpha = (int)(110 + pulse * 145);
                Color dotColor = active
                    ? Color.FromArgb(blinkAlpha, 40, 255, 95)
                    : Color.FromArgb(blinkAlpha, 255, 45, 55);

                DrawBlinkingDot(x + width - 20f, iy + itemHeight / 2f, dotColor);
            }
        }

        float footY = listY + visibleCount * itemHeight;
        new ContainerElement(
            new PointF(x, footY),
            new SizeF(width, footerHeight),
            Color.FromArgb(230, 12, 14, 20)
        ).Draw();

        new TextElement(
            "Стрелки: выбор | Enter: ОК | Backspace: назад | F9: скрыть",
            new PointF(x + width / 2f, footY + 4f),
            0.25f,
            Color.FromArgb(190, 170, 185, 205),
            GTA.UI.Font.ChaletLondon,
            Alignment.Center
        ).Draw();
    }

    private void DrawBlinkingDot(float cx, float cy, Color color)
    {
        Color halo = Color.FromArgb(color.A / 3, color.R, color.G, color.B);
        new ContainerElement(new PointF(cx - 7f, cy - 7f), new SizeF(14f, 14f), halo).Draw();
        new ContainerElement(new PointF(cx - 5f, cy - 3f), new SizeF(10f, 6f), color).Draw();
        new ContainerElement(new PointF(cx - 3f, cy - 5f), new SizeF(6f, 10f), color).Draw();
    }

    private void DrawHint()
    {
        if (string.IsNullOrEmpty(hintText) || Game.GameTime > hintEndTime) return;

        float boxW = 360f;
        float boxH = 76f;
        float bx = GTA.UI.Screen.ScaledWidth - boxW - 22f;
        float by = 22f;

        new ContainerElement(
            new PointF(bx - 2f, by - 2f),
            new SizeF(boxW + 4f, boxH + 4f),
            Color.FromArgb(180, 0, 220, 255)
        ).Draw();

        new ContainerElement(
            new PointF(bx, by),
            new SizeF(boxW, boxH),
            Color.FromArgb(230, 14, 18, 28)
        ).Draw();

        new TextElement(
            hintText,
            new PointF(bx + 12f, by + 10f),
            0.34f,
            Color.White,
            GTA.UI.Font.ChaletLondon,
            Alignment.Left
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
