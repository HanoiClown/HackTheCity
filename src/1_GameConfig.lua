-- All currency and storage quantities are server-side numbers. RAM is measured in MB.
local Config = {}

Config.Version = 3
Config.BuildId = "full-release-v3.0-20261208"
Config.Title = "HACK THE CITY"
Config.Subtitle = "BUILD YOUR NETWORK. OWN THE STREETS."
Config.StartingCoins = 150
Config.MaxEquippedDrones = 3
Config.MaxDroneInventory = 200
Config.SaveInterval = 60
Config.DataStoreName = "HackTheCity_Codex_v1"
Config.LegacyDataStoreNames = {"HackTheCity_Codex_PrivateTest_20261016_B"}
Config.SessionLockSeconds = 180
Config.MaxCoins = 9e15
Config.MaxRebirths = 100
Config.DefaultWalkSpeed = 18
Config.DefaultJumpPower = 50

Config.Palette = {
    Ink = Color3.fromRGB(16, 23, 47),
    Panel = Color3.fromRGB(27, 38, 67),
    Cyan = Color3.fromRGB(45, 231, 255),
    Lime = Color3.fromRGB(181, 255, 76),
    Gold = Color3.fromRGB(255, 204, 70),
    Coral = Color3.fromRGB(255, 89, 111),
    White = Color3.fromRGB(240, 249, 255),
    Muted = Color3.fromRGB(157, 181, 209),
}

Config.Factions = {
    Offensive = {
        Name = "Offensive Hacker",
        Color = Color3.fromRGB(255, 67, 99),
        Accent = Color3.fromRGB(173, 255, 58),
        Weapon = "Glitch-Blaster",
        Description = "Hijack traffic, deploy botnets and turn the city red.",
    },
    Defensive = {
        Name = "Defensive Hacker",
        Color = Color3.fromRGB(56, 155, 255),
        Accent = Color3.fromRGB(255, 211, 86),
        Weapon = "EMP-Taser",
        Description = "Restore the grid, install firewalls and secure the city.",
    },
}

Config.Floors = {
    {Id = 1, Name = "Garage Network", RequiredRebirths = 0, Multiplier = 1},
    {Id = 2, Name = "Industrial Server Farm", RequiredRebirths = 1, Multiplier = 2},
    {Id = 3, Name = "Quantum Research Lab", RequiredRebirths = 3, Multiplier = 5},
    {Id = 4, Name = "Orbital Command", RequiredRebirths = 5, Multiplier = 15},
}

Config.Internet = {
    {Id=1, Name="56 Kbps Dial-Up", Cost=0, UploadRate=12, StepReduction=0, SpeedBonus=0},
    {Id=2, Name="10 Mbps ADSL", Cost=350, UploadRate=70, StepReduction=1, SpeedBonus=.08},
    {Id=3, Name="1 Gbps Fiber", Cost=2200, UploadRate=600, StepReduction=2, SpeedBonus=.16},
    {Id=4, Name="10 Gbps 5G", Cost=14000, UploadRate=5000, StepReduction=3, SpeedBonus=.24},
    {Id=5, Name="100 Gbps Starlink", Cost=95000, UploadRate=55000, StepReduction=4, SpeedBonus=.34},
    {Id=6, Name="Quantum Net (0ms)", Cost=800000, UploadRate=2000000, StepReduction=5, SpeedBonus=.5},
}

Config.Gadgets = {
    {Id=1, Name="Cracked Smartphone", Cost=0, Multiplier=1, Kind="Phone", Color=Color3.fromRGB(87,180,193)},
    {Id=2, Name="Hack Flash Drive", Cost=250, Multiplier=1.65, Kind="USB", Color=Color3.fromRGB(164,255,83)},
    {Id=3, Name="Signal Scanner", Cost=1500, Multiplier=2.7, Kind="Scanner", Color=Color3.fromRGB(255,198,71)},
    {Id=4, Name="Pocket Cyberdeck", Cost=8500, Multiplier=4.8, Kind="Deck", Color=Color3.fromRGB(62,218,255)},
    {Id=5, Name="Holographic Rig", Cost=50000, Multiplier=8.5, Kind="Hologram", Color=Color3.fromRGB(208,103,255)},
    {Id=6, Name="Quantum Implant", Cost=450000, Multiplier=16, Kind="Quantum", Color=Color3.fromRGB(255,245,161)},
}

Config.Backpacks = {
    {Id=1, Name="64 MB SD-Card", Cost=0, Capacity=64, Color=Color3.fromRGB(93,207,197)},
    {Id=2, Name="512 MB Memory Stick", Cost=180, Capacity=512, Color=Color3.fromRGB(148,234,111)},
    {Id=3, Name="4 GB Pocket SSD", Cost=950, Capacity=4096, Color=Color3.fromRGB(255,199,85)},
    {Id=4, Name="32 GB Data Pack", Cost=5200, Capacity=32768, Color=Color3.fromRGB(76,201,255)},
    {Id=5, Name="256 GB Cyber Vault", Cost=28000, Capacity=262144, Color=Color3.fromRGB(167,123,255)},
    {Id=6, Name="2 TB Quantum Crate", Cost=150000, Capacity=2097152, Color=Color3.fromRGB(249,113,201)},
    {Id=7, Name="16 TB Datacenter", Cost=900000, Capacity=16777216, Color=Color3.fromRGB(255,165,76)},
    {Id=8, Name="100 TB Server Rack", Cost=6500000, Capacity=104857600, Color=Color3.fromRGB(242,233,155)},
}

Config.Rarities = {
    Common = {Color=Color3.fromRGB(174,205,217), Order=1, Display="Common"},
    Uncommon = {Color=Color3.fromRGB(155,243,92), Order=2, Display="Uncommon"},
    Rare = {Color=Color3.fromRGB(70,184,255), Order=3, Display="Rare"},
    Epic = {Color=Color3.fromRGB(193,110,255), Order=4, Display="Epic"},
    Mythic = {Color=Color3.fromRGB(255,194,68), Order=5, Display="Mythic"},
    Apex = {Color=Color3.fromRGB(92,255,240), Order=6, Display="Cyber-Apex"},
}
Config.RarityOrder = {"Common","Uncommon","Rare","Epic","Mythic","Apex"}

Config.Drones = {
    {Id="bit_bee", Name="Bit Bee", Rarity="Common", Weight=100,
        IncomeBonus=.08, DataBonus=.06, SpeedBonus=.02, Color=Color3.fromRGB(255,211,88), Kind="Drone"},
    {Id="packet_pup", Name="Packet Pup", Rarity="Common", Weight=100,
        IncomeBonus=.06, DataBonus=.09, SpeedBonus=.02, Color=Color3.fromRGB(117,220,225), Kind="Drone"},
    {Id="cache_cube", Name="Cache Cube", Rarity="Common", Weight=100,
        IncomeBonus=.1, DataBonus=.05, SpeedBonus=.01, Color=Color3.fromRGB(144,199,244), Kind="Cube"},
    {Id="tiny_guard", Name="Tiny Guard", Rarity="Common", Weight=100,
        IncomeBonus=.07, DataBonus=.07, SpeedBonus=.03, Color=Color3.fromRGB(192,214,231), Kind="Shield"},
    {Id="virus_sprite", Name="Virus Sprite", Rarity="Uncommon", Weight=55,
        IncomeBonus=.15, DataBonus=.19, SpeedBonus=.04, Color=Color3.fromRGB(150,255,69), Kind="Virus"},
    {Id="pixel_skull", Name="Pixel Skull", Rarity="Uncommon", Weight=55,
        IncomeBonus=.19, DataBonus=.15, SpeedBonus=.04, Color=Color3.fromRGB(255,111,145), Kind="Skull"},
    {Id="firewall_fin", Name="Firewall Fin", Rarity="Uncommon", Weight=55,
        IncomeBonus=.16, DataBonus=.18, SpeedBonus=.05, Color=Color3.fromRGB(77,175,255), Kind="Shield"},
    {Id="proxy_moth", Name="Proxy Moth", Rarity="Uncommon", Weight=55,
        IncomeBonus=.18, DataBonus=.16, SpeedBonus=.06, Color=Color3.fromRGB(200,255,126), Kind="Drone"},
    {Id="neon_reaper", Name="Neon Reaper", Rarity="Rare", Weight=24,
        IncomeBonus=.32, DataBonus=.35, SpeedBonus=.07, Color=Color3.fromRGB(255,74,109), Kind="Skull"},
    {Id="azure_sentinel", Name="Azure Sentinel", Rarity="Rare", Weight=24,
        IncomeBonus=.35, DataBonus=.32, SpeedBonus=.08, Color=Color3.fromRGB(68,178,255), Kind="Shield"},
    {Id="cipher_orb", Name="Cipher Orb", Rarity="Rare", Weight=24,
        IncomeBonus=.28, DataBonus=.4, SpeedBonus=.08, Color=Color3.fromRGB(106,241,239), Kind="Orb"},
    {Id="overclock_owl", Name="Overclock Owl", Rarity="Rare", Weight=24,
        IncomeBonus=.4, DataBonus=.27, SpeedBonus=.09, Color=Color3.fromRGB(159,138,255), Kind="Drone"},
    {Id="ghost_protocol", Name="Ghost Protocol", Rarity="Epic", Weight=8,
        IncomeBonus=.6, DataBonus=.65, SpeedBonus=.12, Color=Color3.fromRGB(224,158,255), Kind="Skull"},
    {Id="nova_warden", Name="Nova Warden", Rarity="Epic", Weight=8,
        IncomeBonus=.65, DataBonus=.6, SpeedBonus=.12, Color=Color3.fromRGB(125,171,255), Kind="Shield"},
    {Id="singularity", Name="Singularity", Rarity="Epic", Weight=8,
        IncomeBonus=.7, DataBonus=.58, SpeedBonus=.13, Color=Color3.fromRGB(197,94,255), Kind="Orb"},
    {Id="malware_drake", Name="Malware Drake", Rarity="Epic", Weight=8,
        IncomeBonus=.55, DataBonus=.75, SpeedBonus=.14, Color=Color3.fromRGB(157,255,71), Kind="Virus"},
    {Id="root_seraph", Name="Root Seraph", Rarity="Mythic", Weight=1,
        IncomeBonus=1.35, DataBonus=1.25, SpeedBonus=.22, Color=Color3.fromRGB(255,220,108), Kind="Shield"},
    {Id="zero_day", Name="Zero Day", Rarity="Mythic", Weight=1,
        IncomeBonus=1.2, DataBonus=1.5, SpeedBonus=.24, Color=Color3.fromRGB(255,119,90), Kind="Skull"},
    {Id="quantum_king", Name="Quantum King", Rarity="Mythic", Weight=1,
        IncomeBonus=1.6, DataBonus=1.1, SpeedBonus=.2, Color=Color3.fromRGB(255,235,170), Kind="Orb"},
    {Id="infinity_ai", Name="Infinity AI", Rarity="Mythic", Weight=1,
        IncomeBonus=1.4, DataBonus=1.4, SpeedBonus=.25, Color=Color3.fromRGB(255,196,255), Kind="Orb"},
    {Id="apex_falcon", Name="Apex Falcon", Rarity="Apex", Weight=0,
        IncomeBonus=1.8, DataBonus=1.9, SpeedBonus=.32, Color=Color3.fromRGB(92,255,240), Kind="Drone"},
    {Id="apex_hydra", Name="Apex Hydra", Rarity="Apex", Weight=0,
        IncomeBonus=1.7, DataBonus=2.1, SpeedBonus=.34, Color=Color3.fromRGB(255,90,150), Kind="Virus"},
    {Id="apex_bastion", Name="Apex Bastion", Rarity="Apex", Weight=0,
        IncomeBonus=1.95, DataBonus=1.8, SpeedBonus=.3, Color=Color3.fromRGB(130,220,255), Kind="Shield"},
    {Id="apex_singularity", Name="Apex Singularity", Rarity="Apex", Weight=0,
        IncomeBonus=2.2, DataBonus=1.95, SpeedBonus=.33, Color=Color3.fromRGB(255,230,130), Kind="Orb"},
}

Config.Capsules = {
    {Id=1, Name="Streetware Capsule", Cost=650, RequiredRebirths=0, WorldId=1,
        Weights={Common=60,Uncommon=26,Rare=11,Epic=2.8,Mythic=.2}},
    {Id=2, Name="Executive Capsule", Cost=18000, RequiredRebirths=2, WorldId=2,
        Weights={Common=15,Uncommon=35,Rare=35,Epic=13.5,Mythic=1.5}},
    {Id=3, Name="Singularity Capsule", Cost=220000, RequiredRebirths=5, WorldId=3,
        Weights={Common=0,Uncommon=10,Rare=37,Epic=45,Mythic=8}},
}

Config.Worlds = {
    {Id=1, Name="Downtown District", RequiredRebirths=0, Multiplier=1,
        Center=Vector3.new(0,0,0), Color=Color3.fromRGB(68,185,191), Accent=Color3.fromRGB(255,210,91), Size=760},
    {Id=2, Name="Cyber-Plaza Financial City", RequiredRebirths=2, Multiplier=5,
        Center=Vector3.new(2000,0,0), Color=Color3.fromRGB(68,150,226), Accent=Color3.fromRGB(214,130,255), Size=780},
    {Id=3, Name="Quantum Citadel", RequiredRebirths=5, Multiplier=25,
        Center=Vector3.new(4000,0,0), Color=Color3.fromRGB(141,110,224), Accent=Color3.fromRGB(125,255,224), Size=800},
}

Config.Objects = {
    ATM = {Name="BitCash ATM",Reward=16,Steps=5,Cooldown=16,Color=Color3.fromRGB(84,215,177)},
    Camera = {Name="Street Camera",Reward=12,Steps=4,Cooldown=12,Color=Color3.fromRGB(127,187,242)},
    TrafficLight = {Name="Traffic Controller",Reward=18,Steps=5,Cooldown=15,Color=Color3.fromRGB(255,191,77)},
    PowerBox = {Name="Power Grid",Reward=25,Steps=6,Cooldown=20,Color=Color3.fromRGB(180,239,99)},
    Billboard = {Name="Ad Network",Reward=40,Steps=7,Cooldown=24,Color=Color3.fromRGB(255,133,204)},
    Shop = {Name="24/7 Byte Mart",Reward=50,Steps=7,Cooldown=28,Color=Color3.fromRGB(94,227,211)},
    Cafe = {Name="Cache Coffee",Reward=48,Steps=6,Cooldown=26,Color=Color3.fromRGB(246,177,126)},
    Telecom = {Name="Signal Store",Reward=75,Steps=8,Cooldown=32,Color=Color3.fromRGB(129,184,255)},
    Tower = {Name="5G Relay",Reward=140,Steps=9,Cooldown=40,Color=Color3.fromRGB(203,152,255)},
    Bank = {Name="Central BitBank",Reward=220,Steps=10,Cooldown=50,Color=Color3.fromRGB(255,211,100)},
}

Config.TycoonButtons = {
    {Id="belt",Name="Data Conveyor",Floor=1,Cost=50,Income=0,Kind="Conveyor",Position=Vector3.new(-20,0,-12)},
    {Id="dropper1",Name="Packet Dropper",Floor=1,Cost=80,Income=0,Kind="Dropper",Prerequisite="belt",
        Position=Vector3.new(-30,0,-18),DropValue=6,Interval=3},
    {Id="dropper2",Name="Crypto Dropper",Floor=1,Cost=220,Income=0,Kind="Dropper",Prerequisite="dropper1",
        Position=Vector3.new(-21,0,-18),DropValue=11,Interval=2.8},
    {Id="upgrade1",Name="Packet Amplifier",Floor=1,Cost=400,Income=0,Kind="Upgrader",Prerequisite="dropper2",
        Position=Vector3.new(0,0,-12),UpgradeMultiplier=2},
    {Id="dropper3",Name="Encrypted Dropper",Floor=1,Cost=700,Income=0,Kind="Dropper",Prerequisite="upgrade1",
        Position=Vector3.new(-12,0,-18),DropValue=18,Interval=2.5},
    {Id="server1",Name="Garage Rack",Floor=1,Cost=900,Income=12,Kind="Server",Prerequisite="dropper1",Position=Vector3.new(-27,0,10)},
    {Id="server2",Name="Network Rack",Floor=1,Cost=1800,Income=25,Kind="Server",Prerequisite="server1",Position=Vector3.new(-12,0,10)},
    {Id="cooling1",Name="Cold Air Plant",Floor=1,Cost=2600,Income=34,Kind="Cooling",Prerequisite="server2",Position=Vector3.new(3,0,10)},
    {Id="ai1",Name="Learning Cluster",Floor=1,Cost=4500,Income=60,Kind="AICluster",Prerequisite="cooling1",Position=Vector3.new(18,0,10)},
    {Id="core1",Name="Local Mainframe",Floor=1,Cost=7500,Income=100,Kind="Supercomputer",Prerequisite="ai1",Position=Vector3.new(18,0,-12)},
    {Id="rack21",Name="Industrial Rack A",Floor=2,Cost=2800,Income=30,Kind="Server",Position=Vector3.new(-27,0,-15)},
    {Id="rack22",Name="Industrial Rack B",Floor=2,Cost=4200,Income=48,Kind="Server",Prerequisite="rack21",Position=Vector3.new(-12,0,-15)},
    {Id="rack23",Name="Redundant Storage",Floor=2,Cost=7000,Income=72,Kind="Server",Prerequisite="rack22",Position=Vector3.new(3,0,-15)},
    {Id="cold21",Name="Liquid Cooling",Floor=2,Cost=11000,Income=105,Kind="Cooling",Prerequisite="rack23",Position=Vector3.new(20,0,-15)},
    {Id="ai21",Name="Traffic AI",Floor=2,Cost=16000,Income=155,Kind="AICluster",Prerequisite="cold21",Position=Vector3.new(-27,0,5)},
    {Id="rack24",Name="Firewall Array",Floor=2,Cost=23000,Income=220,Kind="Server",Prerequisite="ai21",Position=Vector3.new(-12,0,5)},
    {Id="cold22",Name="Cryo Compressor",Floor=2,Cost=32000,Income=290,Kind="Cooling",Prerequisite="rack24",Position=Vector3.new(3,0,5)},
    {Id="ai22",Name="Predictive Cluster",Floor=2,Cost=45000,Income=400,Kind="AICluster",Prerequisite="cold22",Position=Vector3.new(20,0,5)},
    {Id="server25",Name="Data Lake",Floor=2,Cost=60000,Income=540,Kind="Server",Prerequisite="ai22",Position=Vector3.new(-20,0,23)},
    {Id="core2",Name="Industrial Mainframe",Floor=2,Cost=85000,Income=750,Kind="Supercomputer",Prerequisite="server25",Position=Vector3.new(3,0,23)},
    {Id="quantum31",Name="Qubit Chamber",Floor=3,Cost=45000,Income=350,Kind="QuantumCore",Position=Vector3.new(-27,0,-15)},
    {Id="quantum32",Name="Entangled Array",Floor=3,Cost=68000,Income=520,Kind="QuantumCore",Prerequisite="quantum31",Position=Vector3.new(-12,0,-15)},
    {Id="cold31",Name="Absolute Zero Unit",Floor=3,Cost=100000,Income=760,Kind="Cooling",Prerequisite="quantum32",Position=Vector3.new(3,0,-15)},
    {Id="ai31",Name="Neural Research",Floor=3,Cost=145000,Income=1050,Kind="AICluster",Prerequisite="cold31",Position=Vector3.new(20,0,-15)},
    {Id="server31",Name="Quantum Memory",Floor=3,Cost=200000,Income=1400,Kind="Server",Prerequisite="ai31",Position=Vector3.new(-27,0,5)},
    {Id="quantum33",Name="Probability Engine",Floor=3,Cost=290000,Income=2000,Kind="QuantumCore",Prerequisite="server31",Position=Vector3.new(-12,0,5)},
    {Id="ai32",Name="City Simulation",Floor=3,Cost=400000,Income=2700,Kind="AICluster",Prerequisite="quantum33",Position=Vector3.new(3,0,5)},
    {Id="server32",Name="Infinite Archive",Floor=3,Cost=550000,Income=3700,Kind="Server",Prerequisite="ai32",Position=Vector3.new(20,0,5)},
    {Id="quantum34",Name="Quantum Tunnel",Floor=3,Cost=750000,Income=5000,Kind="QuantumCore",Prerequisite="server32",Position=Vector3.new(-20,0,23)},
    {Id="core3",Name="Research Supercomputer",Floor=3,Cost=1000000,Income=6800,Kind="Supercomputer",Prerequisite="quantum34",Position=Vector3.new(3,0,23)},
    {Id="sat41",Name="Low Orbit Uplink",Floor=4,Cost=500000,Income=3500,Kind="Satellite",Position=Vector3.new(-27,0,-15)},
    {Id="server41",Name="Orbital Relay",Floor=4,Cost=750000,Income=5200,Kind="Server",Prerequisite="sat41",Position=Vector3.new(-12,0,-15)},
    {Id="ai41",Name="Planetary AI",Floor=4,Cost=1100000,Income=7500,Kind="AICluster",Prerequisite="server41",Position=Vector3.new(3,0,-15)},
    {Id="laser41",Name="Orbital Laser",Floor=4,Cost=1600000,Income=11000,Kind="OrbitalLaser",Prerequisite="ai41",Position=Vector3.new(20,0,-15)},
    {Id="quantum41",Name="Singularity Reactor",Floor=4,Cost=2300000,Income=15500,Kind="QuantumCore",Prerequisite="laser41",Position=Vector3.new(-27,0,5)},
    {Id="sat42",Name="Deep Space Dish",Floor=4,Cost=3300000,Income=22000,Kind="Satellite",Prerequisite="quantum41",Position=Vector3.new(-12,0,5)},
    {Id="server42",Name="Interstellar Archive",Floor=4,Cost=4700000,Income=31000,Kind="Server",Prerequisite="sat42",Position=Vector3.new(3,0,5)},
    {Id="laser42",Name="Prismatic Array",Floor=4,Cost=6700000,Income=44000,Kind="OrbitalLaser",Prerequisite="server42",Position=Vector3.new(20,0,5)},
    {Id="ai42",Name="Global Consciousness",Floor=4,Cost=9500000,Income=62000,Kind="AICluster",Prerequisite="laser42",Position=Vector3.new(-20,0,23)},
    {Id="core4",Name="Citywide Supercomputer",Floor=4,Cost=14000000,Income=90000,Kind="Supercomputer",Prerequisite="ai42",Position=Vector3.new(3,0,23)},
}

Config.PvP = {
    StunDuration = 2.5,
    Cooldown = 8,
    Immunity = 8,
    StealFraction = .35,
    Range = 24,
}

Config.QTE = {
    Keys = {"Q","W","E","R","A","S","D","F"},
    TargetTime = 1.65,
    MinHitTime = .12,
    MissPenalty = .15,
    MaxSessionTime = 65,
    Range = 20,
}

Config.Rebirth = {
    BaseCost = 15000,
    CostGrowth = 3,
    IncomeBonus = .35,
}

Config.Tutorial = {
    "Pick a faction. Your garage is a safe zone.",
    "Buy the conveyor and first dropper with your starting BitCash.",
    "Hold E near a city device, then hit the glowing targets.",
    "Carry RAM home and use the upload terminal to earn BitCash.",
    "Upgrade memory, internet and gadgets before tackling bigger targets.",
    "Rival hackers can take 35% of unbanked data outside bases.",
    "Death, resetting or leaving loses all unbanked RAM. Upload before taking risks.",
    "Rebirth rebuilds your tycoon and opens new floors and worlds.",
}

Config.Specializations = {
    Production = {Name="Systems Architect", Description="20% more base income.", Income=1.2, Data=1, Upload=1},
    Hacking = {Name="Network Infiltrator", Description="20% more data from city devices.", Income=1, Data=1.2, Upload=1},
    Support = {Name="Signal Medic", Description="25% faster uploads; protects the heist team.", Income=1, Data=1, Upload=1.25},
}
Config.Expansion = {
    InsuranceCost=250, InsuranceFraction=.25, DroneMaxLevel=5, DroneUpgradeBase=10, DroneLevelBonus=.12,
    PityThreshold=15, PityRarity="Epic", HeistReward=1200, HeistDuration=150, ArenaReward=350,
    ArenaDuration=90, ArenaScoreToWin=5, ArenaSpeed=18, ArenaCooldown=2, ArenaRange=24,
    DodgeCooldown=6, DodgeWindow=.65, Telegraph=.45, ChoiceTarget={Hack=8,Upload=300}, ChoiceReward=450,
    SalvageYield={Common=3,Uncommon=6,Rare=12,Epic=25,Mythic=60,Apex=150},
    HeistRoles={"Breacher","TechSpecialist","Carrier","Lookout"}, EventInterval=240, EventDuration=120,
    EscortDuration=90, EscortReward=500,
}
Config.Heist = {
    BreacherSpeed=1.35, ConsoleDisable=12, ConsoleCooldown=20, CarrierLoot=1.4, CarrierSpeed=1.4,
    LookoutExtend=20, AlarmPenalty=5, HitCooldown=2,
    RoleNames={Breacher="Breacher", TechSpecialist="Tech Specialist", Carrier="Carrier", Lookout="Lookout"},
    RolePerks={
        Breacher="+35% terminal hack speed.",
        TechSpecialist="Disable laser grids and turrets for 12s via side consoles.",
        Carrier="+40% vault loot capacity and speed during Extraction.",
        Lookout="+20s extraction window and highlights patrol paths for squad.",
    },
    LegacyRoleMap={Decoder="Breacher", Runner="Carrier", Shield="Lookout", Engineer="TechSpecialist"},
    Difficulties={
        Standard={Id="Standard", Name="Standard Security", RequiredRebirths=0, Reward=1200, Materials=10, LaserPeriod=4, TurretSpeed=.6},
        HighSecurity={Id="HighSecurity", Name="High-Security Archive", RequiredRebirths=2, Reward=3000, Materials=40, LaserPeriod=2.6, TurretSpeed=1, Trophy="vault"},
    },
}
Config.Skills = {
    Offensive={
        {Id="DDoS", Name="DDoS Surge", Cooldown=18, Radius=22, Slow=.25, Duration=3, UploadJam=.5, Offensive=true,
            Description="AoE pulse jamming nearby rival uploads and slowing them by 25% for 3s."},
        {Id="Cloak", Name="Ghost Cloak", Cooldown=25, Duration=4.5, Transparency=.78, Offensive=false,
            Description="4.5s stealth cloak hiding nameplate and radar until attacking or hacking."},
        {Id="Dash", Name="Packet Dash", Cooldown=10, Distance=26, Offensive=true,
            Description="Short directional cyber-blink with glitch trail. Respects safe zones."},
    },
    Defensive={
        {Id="EMPDome", Name="EMP Dome", Cooldown=22, Duration=4, Radius=14, Block=.5, Damage=10, Interrupt=1, Offensive=false,
            Description="4s mini-shield dome blocking 50% incoming RAM steal and interrupting attackers."},
        {Id="Aegis", Name="Firewall Aegis", Cooldown=16, Duration=2.5, Boost=1.3, Offensive=false,
            Description="Instant cleanse of stun and slow plus 2.5s speed surge."},
        {Id="TracePing", Name="Trace Ping", Cooldown=20, Duration=6, Offensive=false,
            Description="Reveals all Offensive rivals in your district on map and 3D wireframe for 6s."},
    },
}
Config.StealthChip = {Id="StealthChip", Name="Stealth Chip", Duration=4.5, Max=3, Cooldown=5, Transparency=.78, Offensive=false}
Config.DroneTraits = {
    ByKind={Drone="Scout", Virus="Attack", Skull="Attack", Shield="Shield", Cube="Mining", Orb="Mining"},
    Values={
        Scout={Common=.10, Uncommon=.13, Rare=.16, Epic=.19, Mythic=.22, Apex=.25},
        Attack={Common=.10, Uncommon=.12, Rare=.14, Epic=.16, Mythic=.18, Apex=.20},
        Shield={Common=.05, Uncommon=.07, Rare=.09, Epic=.11, Mythic=.13, Apex=.15},
        Mining={Common=.05, Uncommon=.07, Rare=.09, Epic=.11, Mythic=.13, Apex=.15},
    },
    Labels={Scout="Reach & Magnet", Attack="Weapon Cooldown", Shield="Steal Resistance", Mining="Base Income"},
}
Config.Overclock = {Duration=45, Cooldown=300, Multiplier=2, MinSkipCost=1000, SkipSeconds=90}
Config.Market = {Interval=180, Min=.7, Max=1.6, SurgeAt=1.3, CongestedAt=.9, SpikeChance=.1, Spike=2, SpikeDuration=60}
Config.Territory = {Bonus=.15}
Config.DailyQuestPool = {
    {Id="atm_run", Name="ATM Sweep", Description="Hack 10 BitCash ATMs.", Kind="HackType", Detail="ATM", Target=10, Reward=600, Materials=15},
    {Id="arena_win", Name="Fair Duelist", Description="Win 1 Fair Arena match.", Kind="ArenaWin", Target=1, Reward=800, Materials=20},
    {Id="escort_run", Name="Signal Guard", Description="Complete 1 Courier Escort.", Kind="Escort", Target=1, Reward=750, Materials=18},
    {Id="upload_bulk", Name="Bandwidth Surge", Description="Upload 2,000 MB at any terminal.", Kind="Upload", Target=2000, Reward=650, Materials=15},
    {Id="hack_spree", Name="Grid Runner", Description="Hack 25 city devices.", Kind="Hack", Target=25, Reward=900, Materials=22},
    {Id="pvp_steal", Name="Packet Thief", Description="Steal RAM from rivals 3 times.", Kind="Steal", Target=3, Reward=850, Materials=20},
    {Id="heist_clear", Name="Vault Crew", Description="Complete 1 Cooperative Heist.", Kind="Heist", Target=1, Reward=1000, Materials=25},
    {Id="skill_user", Name="Cyber Tactician", Description="Activate cyber-skills 10 times.", Kind="Skill", Target=10, Reward=550, Materials=14},
    {Id="capsule_open", Name="Drone Collector", Description="Open 2 Drone Capsules.", Kind="Capsule", Target=2, Reward=700, Materials=18},
}
Config.LoginRewards = {
    {Day=1, Coins=250, Materials=5, Label="250 BitCash + 5 Mat"},
    {Day=2, Coins=500, Materials=10, Label="500 BitCash + 10 Mat"},
    {Day=3, Coins=900, Materials=15, Label="900 BitCash + 15 Mat"},
    {Day=4, Coins=1500, Materials=20, Label="1.5K BitCash + 20 Mat"},
    {Day=5, Coins=2400, Materials=30, Label="2.4K BitCash + 30 Mat"},
    {Day=6, Coins=4000, Materials=45, Label="4K BitCash + 45 Mat"},
    {Day=7, Coins=6500, Materials=60, Capsule=true, Label="6.5K BitCash + Drone Capsule"},
}
Config.Achievements = {
    {Id="packet_phantom", Name="Packet Phantom", Description="Steal RAM from rivals 10 times.", Stat="Steals", Target=10, Title="Packet Phantom", Reward=1000},
    {Id="grid_guardian", Name="Grid Guardian", Description="Complete 150 city hacks.", Stat="TotalHacks", Target=150, Title="Grid Guardian", Reward=1200},
    {Id="tycoon_architect", Name="Tycoon Architect", Description="Purchase 20 base upgrades in one run.", Stat="PurchasesCount", Target=20, Title="Tycoon Architect", Reward=1500},
    {Id="heist_mastermind", Name="Heist Mastermind", Description="Complete 5 Cooperative Heists.", Stat="Heists", Target=5, Title="Heist Mastermind", Reward=2000},
    {Id="vault_breaker", Name="Vault Breaker", Description="Clear a High-Security Heist.", Stat="HighSecHeists", Target=1, Title="Vault Breaker", Reward=2500},
    {Id="arena_champion", Name="Arena Champion", Description="Win 5 Fair Arena matches.", Stat="ArenaWins", Target=5, Title="Arena Champion", Reward=1200},
    {Id="courier_captain", Name="Courier Captain", Description="Complete 5 Courier Escorts.", Stat="Escorts", Target=5, Title="Courier Captain", Reward=1200},
    {Id="reborn", Name="System Reboot", Description="Reach Rebirth 1.", Stat="Rebirths", Target=1, Title="Reborn Hacker", Reward=800},
    {Id="quantum_legend", Name="Quantum Legend", Description="Reach Rebirth 5.", Stat="Rebirths", Target=5, Title="Quantum Legend", Reward=3000},
    {Id="fusion_engineer", Name="Fusion Engineer", Description="Perform 3 Drone Fusions.", Stat="Fusions", Target=3, Title="Fusion Engineer", Reward=1500},
    {Id="apex_handler", Name="Apex Handler", Description="Own a Cyber-Apex drone.", Stat="ApexOwned", Target=1, Title="Apex Handler", Reward=3500},
    {Id="bounty_hunter", Name="Bounty Hunter", Description="Claim 5 PvP bounties.", Stat="BountiesClaimed", Target=5, Title="Bounty Hunter", Reward=1800},
    {Id="loyal_signal", Name="Loyal Signal", Description="Reach a 7-day login streak.", Stat="BestStreak", Target=7, Title="Loyal Signal", Reward=1500},
    {Id="cyber_adept", Name="Cyber Adept", Description="Use active cyber-skills 100 times.", Stat="SkillsUsed", Target=100, Title="Cyber Adept", Reward=1200},
    {Id="data_baron", Name="Data Baron", Description="Earn 1,000,000 lifetime BitCash.", Stat="LifetimeEarned", Target=1000000, Title="Data Baron", Reward=2500},
}
Config.VendorDeals = {
    {Id="stim", Name="QTE Speed Stim", Description="+30% QTE hack speed for 3 minutes.", BaseCoins=450, BaseMaterials=12, Kind="Stim", Duration=180},
    {Id="chip", Name="Stealth Chip", Description="1-use Ghost Cloak charge (hold up to 3).", BaseCoins=600, BaseMaterials=16, Kind="StealthChip", Amount=1},
    {Id="salvage", Name="Discount Salvage Core", Description="25 Salvage Materials for drone upgrades.", BaseCoins=700, BaseMaterials=0, Kind="Materials", Amount=25},
}
Config.StoryContracts = {
    {Id="signal",Name="First Signal",Description="Hack three city devices.",Kind="Hack",Target=3,Reward=200},
    {Id="bank",Name="Bank the Evidence",Description="Upload 120 MB at a terminal.",Kind="Upload",Target=120,Reward=350},
    {Id="network",Name="Build Your Network",Description="Purchase two base or equipment upgrades.",Kind="Purchase",Target=2,Reward=500},
    {Id="crew",Name="A Trusted Crew",Description="Complete one cooperative heist.",Kind="Heist",Target=1,Reward=1500},
    {Id="courier",Name="Keep the Signal Moving",Description="Complete one city escort.",Kind="Escort",Target=1,Reward=1000},
}
Config.Decor = {
    {Id="cyan",Slot="Theme",Name="Classic Cyan",Cost=0,Color=Color3.fromRGB(45,231,255),Accent=Color3.fromRGB(181,255,76)},
    {Id="sunset",Slot="Theme",Name="Sunset Circuit",Cost=300,Color=Color3.fromRGB(255,125,89),Accent=Color3.fromRGB(255,211,90)},
    {Id="mint",Slot="Theme",Name="Mint Network",Cost=300,Color=Color3.fromRGB(114,240,190),Accent=Color3.fromRGB(186,155,255)},
    {Id="terminal",Slot="Sign",Name="Terminal Sign",Cost=0},
    {Id="circuit",Slot="Sign",Name="Circuit Sign",Cost=200},
    {Id="bench",Slot="Furniture",Name="Crew Bench",Cost=250},
    {Id="rack",Slot="Furniture",Name="Display Rack",Cost=500},
    {Id="rookie",Slot="Trophy",Name="First Signal Trophy",Cost=0},
    {Id="veteran",Slot="Trophy",Name="Rebirth Trophy",Cost=1000,RequiredRebirths=1},
    {Id="vault",Slot="Trophy",Name="Vault Breaker Trophy",Cost=0,Unlock="HighSecurityHeist",Description="Unlocked by clearing a High-Security Heist."},
}
Config.Monetization = {
    UniverseId=10771111819, MaxBoostSeconds=86400, MaxReceipts=10000,
    Products={
        {Key="Tip5",SKU="Tip5",Name="Small Thank You",Description="Support the game. No gameplay advantage.",ProductId=3718936466,Kind="Tip",Price=5},
        {Key="Tip10",SKU="Tip10",Name="Friendly Thank You",Description="Support the game. No gameplay advantage.",ProductId=3718936534,Kind="Tip",Price=10},
        {Key="Tip25",SKU="Tip25",Name="Crew Thank You",Description="Support the game. No gameplay advantage.",ProductId=3718936557,Kind="Tip",Price=25},
        {Key="Tip49",SKU="Tip49",Name="City Thank You",Description="Support the game. No gameplay advantage.",ProductId=3718936566,Kind="Tip",Price=49},
        {Key="Tip99",SKU="Tip99",Name="Huge Thank You",Description="Support the game. No gameplay advantage.",ProductId=3718936572,Kind="Tip",Price=99},
        {Key="CyanTrail",SKU="CyanTrail",Name="Cyan Signal Trail",Description="Permanent cyan cosmetic trail.",ProductId=3718936602,Kind="Cosmetic",Price=19,Category="Trail",CosmeticId="CyanTrail"},
        {Key="SunsetTrail",SKU="SunsetTrail",Name="Sunset Signal Trail",Description="Permanent orange cosmetic trail.",ProductId=3718936608,Kind="Cosmetic",Price=29,Category="Trail",CosmeticId="SunsetTrail"},
        {Key="AuroraTrail",SKU="AuroraTrail",Name="Aurora Signal Trail",Description="Permanent aurora cosmetic trail.",ProductId=3718936622,Kind="Cosmetic",Price=49,Category="Trail",CosmeticId="AuroraTrail"},
        {Key="GoldTitle",SKU="GoldTitle",Name="Golden Supporter Title",Description="Permanent cosmetic supporter title.",ProductId=3718936679,Kind="Cosmetic",Price=39,Category="Title",CosmeticId="GoldTitle"},
        {Key="NeonDecor",SKU="NeonDecor",Name="Neon Base Trim",Description="Permanent cosmetic base decoration.",ProductId=3718936686,Kind="Cosmetic",Price=49,Category="Decor",CosmeticId="NeonDecor"},
        {Key="UploadBoost",SKU="UploadBoost",Name="Upload Boost · 15 Minutes",Description="25% faster uploads for 15 real-time minutes; offline time counts.",ProductId=3718936692,Kind="Boost",Price=19,Category="Upload",Duration=900},
        {Key="IncomeBoost",SKU="IncomeBoost",Name="Income Boost · 15 Minutes",Description="25% more base income for 15 real-time minutes; offline time counts.",ProductId=3718936696,Kind="Boost",Price=29,Category="Income",Duration=900},
    },
}

local droneLookup = {}
for _, drone in ipairs(Config.Drones) do
    droneLookup[drone.Id] = drone
end

local buttonLookup = {}
for _, button in ipairs(Config.TycoonButtons) do
    buttonLookup[button.Id] = button
end

local achievementLookup = {}
local titleLookup = {}
for _, achievement in ipairs(Config.Achievements) do
    achievementLookup[achievement.Id] = achievement
    if achievement.Title and achievement.Title ~= "" then
        titleLookup[achievement.Id] = achievement.Title
    end
end

local skillLookup = {}
for factionName, list in pairs(Config.Skills) do
    skillLookup[factionName] = {}
    for _, skill in ipairs(list) do
        skillLookup[factionName][skill.Id] = skill
    end
end

local function deterministicHash(seed)
    local x = math.abs(math.floor(seed)) % 2147483647
    x = (x * 1103515245 + 12345) % 2147483647
    x = (x * 48271 + 69621) % 2147483647
    return x
end

local function validNumber(value, fallback)
    if type(value) ~= "number" then
        return fallback
    end
    local n = value :: number
    if n ~= n or math.abs(n) == math.huge then
        return fallback
    end
    return n
end

local function tierIndex(value, count)
    return math.clamp(math.floor(validNumber(value, 1)), 1, count)
end

function Config.FormatNumber(value)
    local number = validNumber(value, 0)
    local magnitude = math.abs(number)
    local units = {
        {1e15, "Q"},
        {1e12, "T"},
        {1e9, "B"},
        {1e6, "M"},
        {1e3, "K"},
    }
    for _, unit in ipairs(units) do
        if magnitude >= unit[1] then
            local scaled = number / unit[1]
            local precision = math.abs(scaled) >= 100 and 0 or 1
            return string.format("%." .. precision .. "f%s", scaled, unit[2])
        end
    end
    return tostring(math.floor(number))
end

function Config.FormatData(value)
    local mb = math.max(0, validNumber(value, 0))
    if mb >= 1024 * 1024 then
        return string.format("%.1f TB", mb / (1024 * 1024))
    elseif mb >= 1024 then
        return string.format("%.1f GB", mb / 1024)
    end
    return string.format("%.0f MB", mb)
end

function Config.GetDrone(id)
    return droneLookup[id]
end

function Config.GetTycoonButton(id)
    return buttonLookup[id]
end

function Config.GetWorld(id)
    if type(id) ~= "number" or id ~= math.floor(id) then
        return nil
    end
    return Config.Worlds[id]
end

function Config.GetRebirthCost(rebirths)
    local count = math.clamp(math.floor(validNumber(rebirths, 0)), 0, Config.MaxRebirths)
    return math.min(Config.MaxCoins, math.floor(Config.Rebirth.BaseCost * Config.Rebirth.CostGrowth ^ count))
end

function Config.GetCapacity(profile)
    local index = tierIndex(profile.Backpack, #Config.Backpacks)
    return Config.Backpacks[index].Capacity
end

function Config.GetFloorCount(rebirths)
    local count = 1
    local value = validNumber(rebirths, 0)
    for _, floor in ipairs(Config.Floors) do
        if value >= floor.RequiredRebirths then
            count = floor.Id
        end
    end
    return count
end

function Config.GetDroneBonuses(profile)
    local bonuses = {Income=1, Data=1, Speed=1}
    local owned = {}
    for _, entry in ipairs(profile.OwnedDrones or {}) do
        if type(entry) == "table" and type(entry.Uid) == "string" then
            owned[entry.Uid] = droneLookup[entry.Id]
        end
    end
    local seen = {}
    local count = 0
    for _, uid in ipairs(profile.EquippedDrones or {}) do
        local drone = owned[uid]
        if drone and not seen[uid] and count < Config.MaxEquippedDrones then
            seen[uid] = true
            count += 1
            local level = math.clamp(math.floor(validNumber((profile.DroneLevels or {})[uid], 0)), 0, Config.Expansion.DroneMaxLevel)
            local upgrade = 1 + level * Config.Expansion.DroneLevelBonus
            bonuses.Income += drone.IncomeBonus * upgrade
            bonuses.Data += drone.DataBonus * upgrade
            bonuses.Speed += drone.SpeedBonus * upgrade
        end
    end
    return bonuses
end

function Config.GetQTESteps(profile, objectType)
    local object = Config.Objects[objectType] or Config.Objects.ATM
    local internet = Config.Internet[tierIndex(profile.Internet, #Config.Internet)]
    return math.max(2, object.Steps - internet.StepReduction)
end

function Config.GetUploadRate(profile)
    local internet = Config.Internet[tierIndex(profile.Internet, #Config.Internet)]
    local specialization = Config.Specializations[profile.Specialization]
    local deadline=profile.Monetization and profile.Monetization.Boosts and profile.Monetization.Boosts.UploadUntil
    local boost=type(deadline)=="number" and deadline>os.time() and 1.25 or 1
    return internet.UploadRate * Config.GetDroneBonuses(profile).Speed * (specialization and specialization.Upload or 1) * boost
end

function Config.GetDataMultiplier(profile)
    local gadget = Config.Gadgets[tierIndex(profile.Gadget, #Config.Gadgets)]
    local rebirth = math.max(0, validNumber(profile.Rebirths, 0))
    local specialization = Config.Specializations[profile.Specialization]
    return gadget.Multiplier * Config.GetDroneBonuses(profile).Data * (1 + rebirth * .15) * (specialization and specialization.Data or 1)
end

function Config.GetDroneTraits(profile)
    local best = {Scout=0, Attack=0, Shield=0, Mining=0}
    local owned = {}
    for _, entry in ipairs(profile and profile.OwnedDrones or {}) do
        if type(entry) == "table" and type(entry.Uid) == "string" then
            owned[entry.Uid] = droneLookup[entry.Id]
        end
    end
    local seen = {}
    local count = 0
    for _, uid in ipairs(profile and profile.EquippedDrones or {}) do
        local drone = owned[uid]
        if drone and not seen[uid] and count < Config.MaxEquippedDrones then
            seen[uid] = true
            count += 1
            local trait = Config.DroneTraits.ByKind[drone.Kind]
            local tableForTrait = trait and Config.DroneTraits.Values[trait]
            local val = tableForTrait and tableForTrait[drone.Rarity] or 0
            if trait and val > best[trait] then
                best[trait] = val
            end
        end
    end
    local vals = Config.DroneTraits.Values
    local reach = math.min(vals.Scout.Apex, best.Scout)
    local atk = math.min(vals.Attack.Apex, best.Attack)
    local resist = math.min(vals.Shield.Apex, best.Shield)
    local mining = math.min(vals.Mining.Apex, best.Mining)
    return {Reach=1 + reach, AttackCooldown=1 - atk, StealResist=resist, Mining=1 + mining}
end

function Config.GetIncomeMultiplier(profile)
    local rebirths = math.max(0, validNumber(profile.Rebirths, 0))
    local specialization = Config.Specializations[profile.Specialization]
    local deadline=profile.Monetization and profile.Monetization.Boosts and profile.Monetization.Boosts.IncomeUntil
    local boost=type(deadline)=="number" and deadline>os.time() and 1.25 or 1
    local overclockUntil = profile.OverclockUntil
    local overclock = type(overclockUntil)=="number" and overclockUntil>os.time() and Config.Overclock.Multiplier or 1
    local mining = Config.GetDroneTraits(profile).Mining
    return (1 + rebirths * Config.Rebirth.IncomeBonus) * Config.GetDroneBonuses(profile).Income * (specialization and specialization.Income or 1) * boost * mining * overclock
end

function Config.GetWalkSpeed(profile)
    local internet = Config.Internet[tierIndex(profile.Internet, #Config.Internet)]
    local droneBonus = Config.GetDroneBonuses(profile).Speed - 1
    return math.min(30, Config.DefaultWalkSpeed * (1 + internet.SpeedBonus + droneBonus * .15))
end

function Config.GetCapsuleOdds(capsuleId)
    local capsule = Config.Capsules[capsuleId]
    if not capsule then
        return {}
    end
    local sum = 0
    for _, weight in pairs(capsule.Weights) do
        sum += weight
    end
    local odds = {}
    for name, info in pairs(Config.Rarities) do
        if capsule.Weights[name] ~= nil then
            table.insert(odds, {
                Rarity=name,
                Percent=(capsule.Weights[name] or 0) / math.max(1, sum) * 100,
                Order=info.Order,
            })
        end
    end
    table.sort(odds, function(a, b)
        return a.Order < b.Order
    end)
    return odds
end

function Config.GetSkill(faction, slot, loadout)
    if slot == 4 then
        return Config.StealthChip
    end
    local list = Config.Skills[faction]
    if not list or type(slot) ~= "number" or slot < 1 or slot > #list or slot ~= math.floor(slot) then
        return nil
    end
    if type(loadout) == "table" and type(loadout[slot]) == "string" then
        local byId = skillLookup[faction] and skillLookup[faction][loadout[slot]]
        if byId then
            return byId
        end
    end
    return list[slot]
end

function Config.CanUseSkill(faction, slot, mode, inSafeZone, now, readyAt, loadout)
    local skill = Config.GetSkill(faction, slot, loadout)
    if not skill then
        return false, "Choose a faction and valid skill slot."
    end
    if mode ~= "City" then
        if mode == "Arena" then
            return false, "Skills are disabled in the Fair Arena."
        end
        return false, "Skills are disabled during a heist."
    end
    if skill.Offensive and inSafeZone == true then
        return false, "Offensive skills cannot be used inside a safe zone."
    end
    local current = validNumber(now, 0)
    local ready = validNumber(readyAt, 0)
    if ready > current then
        return false, skill.Name .. " cooling down: " .. math.ceil(ready - current) .. "s."
    end
    return true, ""
end

function Config.ApplyDome(amount, protected)
    local value = math.max(0, validNumber(amount, 0))
    if protected == true then
        return value * (1 - Config.Skills.Defensive[1].Block)
    end
    return value
end

function Config.FusionNextRarity(rarity)
    for index, name in ipairs(Config.RarityOrder) do
        if name == rarity then
            return Config.RarityOrder[index + 1]
        end
    end
    return nil
end

function Config.SelectFusionCandidates(profile, rarity)
    local nextRarity = Config.FusionNextRarity(rarity)
    if not nextRarity then
        return nil, "This rarity is already at Cyber-Apex maximum."
    end
    if type(profile) ~= "table" then
        return nil, "Profile unavailable."
    end
    local equipped = {}
    for _, uid in ipairs(profile.EquippedDrones or {}) do
        equipped[uid] = true
    end
    local favorites = profile.DroneFavorites or {}
    local levels = profile.DroneLevels or {}
    local pool = {}
    for _, entry in ipairs(profile.OwnedDrones or {}) do
        if type(entry) == "table" and type(entry.Uid) == "string" then
            local def = droneLookup[entry.Id]
            if def and def.Rarity == rarity and not equipped[entry.Uid] and not favorites[entry.Uid] then
                table.insert(pool, {
                    Uid = entry.Uid,
                    Level = math.clamp(math.floor(validNumber(levels[entry.Uid], 0)), 0, Config.Expansion.DroneMaxLevel),
                })
            end
        end
    end
    if #pool < 3 then
        return nil, "Need 3 unequipped, unfavorited " .. tostring(rarity) .. " drones to fuse."
    end
    table.sort(pool, function(a, b)
        if a.Level ~= b.Level then
            return a.Level < b.Level
        end
        return a.Uid < b.Uid
    end)
    return {pool[1].Uid, pool[2].Uid, pool[3].Uid}, nil
end

function Config.FusionRefund(levels)
    local total = 0
    for _, raw in ipairs(levels or {}) do
        local level = math.clamp(math.floor(validNumber(raw, 0)), 0, Config.Expansion.DroneMaxLevel)
        total += Config.Expansion.DroneUpgradeBase * level * (level + 1) / 2
    end
    return math.floor(total * 0.5)
end

function Config.GetMarket(serverTime)
    local t = math.max(0, validNumber(serverTime, 0))
    local cfg = Config.Market
    local slot = math.floor(t / cfg.Interval)
    local offset = t - slot * cfg.Interval
    local spikeRoll = (deterministicHash(slot * 7919 + 97) % 1000) / 1000
    local spikeCandidate = spikeRoll < cfg.SpikeChance and ((deterministicHash(slot * 3571 + 13) % #Config.Worlds) + 1) or 0
    local spikeActive = spikeCandidate > 0 and offset < cfg.SpikeDuration
    local spikeWorld = spikeActive and spikeCandidate or 0
    local spikeUntil = spikeActive and (slot * cfg.Interval + cfg.SpikeDuration) or 0
    local worlds = {}
    for worldId = 1, #Config.Worlds do
        if spikeWorld == worldId then
            worlds[worldId] = {Multiplier=cfg.Spike, Label="ZERO-DAY SPIKE"}
        else
            local unit = (deterministicHash(slot * 104729 + worldId * 31337) % 10000) / 10000
            local raw = cfg.Min + unit * (cfg.Max - cfg.Min)
            local mult = math.clamp(math.floor(raw * 20 + 0.5) / 20, cfg.Min, cfg.Max)
            local label = mult >= cfg.SurgeAt and "SURGE" or mult <= cfg.CongestedAt and "CONGESTED" or "STABLE"
            worlds[worldId] = {Multiplier=mult, Label=label}
        end
    end
    return {Slot=slot, NextAt=(slot + 1) * cfg.Interval, SpikeWorld=spikeWorld, SpikeUntil=spikeUntil, Worlds=worlds}
end

function Config.GetUploadPayout(ram, market, territory)
    local r = math.max(0, validNumber(ram, 0))
    local m = math.max(0, validNumber(market, 1))
    local t = math.max(0, validNumber(territory, 1))
    return math.min(Config.MaxCoins, math.floor(r * m * t))
end

function Config.NormalizedScore(total, contributors)
    local count = math.floor(math.max(0, validNumber(contributors, 0)))
    if count <= 0 then
        return 0
    end
    return math.max(0, validNumber(total, 0)) / count
end

function Config.ResolveDistrictOwner(prev, off, def)
    local o = validNumber(off, 0)
    local d = validNumber(def, 0)
    if o > d then
        return "Offensive"
    elseif d > o then
        return "Defensive"
    end
    if prev == "Offensive" or prev == "Defensive" then
        return prev
    end
    return "Neutral"
end

function Config.TerritoryMultiplier(owner, faction)
    if (owner == "Offensive" or owner == "Defensive") and owner == faction then
        return 1 + Config.Territory.Bonus
    end
    return 1
end

function Config.GetDayKey(timestamp)
    return math.floor(math.max(0, validNumber(timestamp, 0)) / 86400)
end

function Config.GetDailyQuests(day)
    local d = math.floor(math.max(0, validNumber(day, 0)))
    local pool = Config.DailyQuestPool
    local indices = {}
    for i = 1, #pool do
        indices[i] = i
    end
    for i = #indices, 2, -1 do
        local j = (deterministicHash(d * 1009 + i * 271) % i) + 1
        indices[i], indices[j] = indices[j], indices[i]
    end
    return {pool[indices[1]], pool[indices[2]], pool[indices[3]]}
end

function Config.RollDaily(daily, day)
    local d = math.floor(math.max(0, validNumber(day, 0)))
    if type(daily) == "table" and daily.Day == d then
        local progress = {}
        local claimed = {}
        for i = 1, 3 do
            progress[i] = math.max(0, validNumber(type(daily.Progress) == "table" and daily.Progress[i] or 0, 0))
            claimed[i] = type(daily.Claimed) == "table" and daily.Claimed[i] == true or false
        end
        return {Day=d, Progress=progress, Claimed=claimed}
    end
    return {Day=d, Progress={0,0,0}, Claimed={false,false,false}}
end

function Config.NextLoginStreak(lastDay, streak, today)
    local ld = math.floor(validNumber(lastDay, -1))
    local st = math.clamp(math.floor(validNumber(streak, 0)), 0, #Config.LoginRewards)
    local td = math.floor(math.max(0, validNumber(today, 0)))
    if ld == td then
        return st, true
    end
    if ld == td - 1 then
        local nextStreak = st >= #Config.LoginRewards and 1 or (st + 1)
        return nextStreak, false
    end
    return 1, false
end

function Config.GetAchievement(id)
    return achievementLookup[id]
end

function Config.GetTitleName(id)
    return titleLookup[id] or ""
end

function Config.EvaluateAchievements(profile)
    if type(profile) ~= "table" then
        return {}
    end
    local existing = type(profile.Achievements) == "table" and profile.Achievements or {}
    local stats = type(profile.Stats) == "table" and profile.Stats or {}
    local purchasesCount = 0
    for _, owned in pairs(type(profile.Purchases) == "table" and profile.Purchases or {}) do
        if owned == true then
            purchasesCount += 1
        end
    end
    local apexOwned = 0
    for _, entry in ipairs(type(profile.OwnedDrones) == "table" and profile.OwnedDrones or {}) do
        local def = type(entry) == "table" and droneLookup[entry.Id]
        if def and def.Rarity == "Apex" then
            apexOwned += 1
        end
    end
    local values = {
        Steals = validNumber(stats.Steals, 0),
        TotalHacks = validNumber(profile.TotalHacks, 0),
        PurchasesCount = purchasesCount,
        Heists = validNumber(stats.Heists, 0),
        HighSecHeists = validNumber(stats.HighSecHeists, 0),
        ArenaWins = validNumber(stats.ArenaWins, 0),
        Escorts = validNumber(stats.Escorts, 0),
        Rebirths = validNumber(profile.Rebirths, 0),
        Fusions = validNumber(stats.Fusions, 0),
        ApexOwned = apexOwned,
        BountiesClaimed = validNumber(stats.BountiesClaimed, 0),
        BestStreak = type(profile.Login) == "table" and validNumber(profile.Login.Best, 0) or 0,
        SkillsUsed = validNumber(stats.SkillsUsed, 0),
        LifetimeEarned = validNumber(profile.LifetimeEarned, 0),
    }
    local unlocked = {}
    for _, achievement in ipairs(Config.Achievements) do
        if not existing[achievement.Id] and (values[achievement.Stat] or 0) >= achievement.Target then
            table.insert(unlocked, achievement.Id)
        end
    end
    return unlocked
end

function Config.GetVendorDeals(worldId, slot)
    local world = Config.GetWorld(worldId) or Config.Worlds[1]
    local s = math.floor(math.max(0, validNumber(slot, 0)))
    local mult = math.max(1, world.Multiplier)
    local out = {}
    for index, deal in ipairs(Config.VendorDeals) do
        local roll = deterministicHash(s * 5381 + world.Id * 97 + index * 31)
        local discount = 0.7 + (roll % 21) * 0.01
        local useMaterials = deal.BaseMaterials > 0 and (roll % 3 == 0)
        local coinsCost = useMaterials and 0 or math.max(100, math.floor(deal.BaseCoins * mult * discount))
        local materialsCost = useMaterials and math.max(4, math.floor(deal.BaseMaterials * discount)) or 0
        table.insert(out, {
            Id = deal.Id,
            Name = deal.Name,
            Description = deal.Description,
            Kind = deal.Kind,
            Duration = deal.Duration,
            Amount = deal.Amount,
            CoinsCost = coinsCost,
            MaterialsCost = materialsCost,
            DiscountPercent = math.floor((1 - discount) * 100 + 0.5),
        })
    end
    return out
end

function Config.GetBounty(ram, capacity, worldMultiplier)
    local r = math.max(0, validNumber(ram, 0))
    local c = math.max(1, validNumber(capacity, 64))
    local w = math.max(1, validNumber(worldMultiplier, 1))
    if r < 256 or r < 0.6 * c then
        return 0
    end
    return math.floor(math.min(5000, 25 + r * 0.02 * w))
end

function Config.Validate()
    local knownButtons = {}
    local knownDrones = {}
    local floorCounts = {0,0,0,0}
    for _, drone in ipairs(Config.Drones) do
        assert(not knownDrones[drone.Id], "Duplicate drone id: " .. drone.Id)
        assert(Config.Rarities[drone.Rarity], "Unknown drone rarity")
        assert(drone.IncomeBonus >= 0 and drone.DataBonus >= 0, "Negative drone bonus")
        knownDrones[drone.Id] = true
    end
    for _, button in ipairs(Config.TycoonButtons) do
        assert(not knownButtons[button.Id], "Duplicate button: " .. button.Id)
        assert(Config.Floors[button.Floor], "Unknown button floor")
        assert(button.Cost >= 0 and button.Income >= 0, "Negative tycoon economy")
        knownButtons[button.Id] = true
        floorCounts[button.Floor] += 1
    end
    for _, button in ipairs(Config.TycoonButtons) do
        assert(not button.Prerequisite or knownButtons[button.Prerequisite], "Missing prerequisite")
        local cursor = button
        local visited = {}
        while cursor and cursor.Prerequisite do
            assert(not visited[cursor.Id], "Cyclic tycoon prerequisite")
            visited[cursor.Id] = true
            cursor = buttonLookup[cursor.Prerequisite]
        end
    end
    for _, count in ipairs(floorCounts) do
        assert(count >= 8, "Incomplete floor balance")
    end
    for _, capsule in ipairs(Config.Capsules) do
        local sum = 0
        for rarity, weight in pairs(capsule.Weights) do
            assert(Config.Rarities[rarity] and weight >= 0, "Invalid capsule odds")
            assert(rarity ~= "Apex", "Apex drones are fusion-only")
            sum += weight
        end
        assert(sum > 0, "Empty capsule")
    end
    assert(#Config.DailyQuestPool >= 9, "Daily quest pool too small")
    assert(#Config.LoginRewards == 7 and Config.LoginRewards[7].Capsule == true, "7-day login streak required")
    assert(#Config.Achievements >= 14, "Achievements table incomplete")
    assert(#Config.Skills.Offensive == 3 and #Config.Skills.Defensive == 3, "Three skills per faction required")
    assert(#Config.VendorDeals >= 3, "Vendor deals required")
    for _, rarity in ipairs(Config.RarityOrder) do
        assert(Config.Rarities[rarity], "Missing rarity " .. rarity)
    end
    return true
end

return Config
