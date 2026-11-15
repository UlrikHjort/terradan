-- ***************************************************************************
--                            Ada Empires - Rules
--
--           Copyright (C) 2026 By Ulrik Hørlyk Hjort
--
-- Permission is hereby granted, free of charge, to any person obtaining
-- a copy of this software and associated documentation files (the
-- "Software"), to deal in the Software without restriction, including
-- without limitation the rights to use, copy, modify, merge, publish,
-- distribute, sublicense, and/or sell copies of the Software, and to
-- permit persons to whom the Software is furnished to do so, subject to
-- the following conditions:
--
-- The above copyright notice and this permission notice shall be
-- included in all copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
-- EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
-- MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
-- NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
-- LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
-- OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
-- WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
-- ***************************************************************************

--  Static game rules: terrain, units, techs, buildings, governments, civs.

with Civ_Types; use Civ_Types;

package Rules is

   type Yield is record
      Food, Shields, Trade : Integer := 0;
   end record;

   function "+" (A, B : Yield) return Yield;

   ------------------------------------------------------------------
   type Terrain_Info is record
      Name          : Name_String;
      Base          : Yield;
      Bonus         : Yield;           --  extra yield from a special resource
      Special_Name  : Name_String;
      Move_Cost     : Positive;        --  in whole moves
      Defense       : Positive;        --  percent
      Irr_Bonus     : Natural;         --  food from irrigation (0 = none)
      Mine_Bonus    : Natural;         --  shields from a mine (0 = none)
      Road_Trade    : Boolean;         --  +1 trade from a road
      Road_Turns    : Natural;
      Irr_Turns     : Natural;
      Mine_Turns    : Natural;
      Irr_Result    : Terrain_Kind;    --  /= self : "irrigating" clears land
   end record;

   type Terrain_Table_Type is array (Terrain_Kind) of Terrain_Info;
   Terrain_Table : constant Terrain_Table_Type :=
     (Ocean => (To_Name ("Ocean"), (1, 0, 2), (2, 0, 0), To_Name ("Fish"),
                1, 100, 0, 0, False, 0, 0, 0, Ocean),
      Grassland => (To_Name ("Grassland"), (2, 0, 0), (0, 1, 0),
                    To_Name ("Resources"), 1, 100, 1, 0, True, 2, 5, 0,
                    Grassland),
      Plains => (To_Name ("Plains"), (1, 1, 0), (0, 2, 0), To_Name ("Horses"),
                 1, 100, 1, 0, True, 2, 5, 0, Plains),
      Desert => (To_Name ("Desert"), (0, 1, 0), (3, 0, 0), To_Name ("Oasis"),
                 1, 100, 1, 1, True, 2, 5, 5, Desert),
      Tundra => (To_Name ("Tundra"), (1, 0, 0), (2, 0, 0), To_Name ("Game"),
                 1, 100, 0, 0, False, 2, 0, 0, Tundra),
      Arctic => (To_Name ("Arctic"), (0, 0, 0), (2, 0, 0), To_Name ("Seals"),
                 2, 100, 0, 0, False, 4, 0, 0, Arctic),
      Forest => (To_Name ("Forest"), (1, 2, 0), (2, 0, 0),
                 To_Name ("Pheasant"), 2, 125, 0, 0, False, 4, 5, 0, Plains),
      Jungle => (To_Name ("Jungle"), (1, 0, 0), (0, 0, 4), To_Name ("Gems"),
                 2, 125, 0, 0, False, 4, 15, 0, Grassland),
      Swamp => (To_Name ("Swamp"), (1, 0, 0), (0, 4, 0), To_Name ("Peat"),
                2, 125, 0, 0, False, 4, 15, 0, Grassland),
      Hills => (To_Name ("Hills"), (1, 0, 0), (0, 2, 0), To_Name ("Coal"),
                2, 150, 1, 3, False, 4, 10, 10, Hills),
      Mountains => (To_Name ("Mountains"), (0, 1, 0), (0, 0, 6),
                    To_Name ("Gold"), 3, 200, 0, 1, False, 6, 0, 10,
                    Mountains));

   ------------------------------------------------------------------
   type Unit_Info is record
      Name     : Name_String;
      Abbrev   : String (1 .. 2);
      Attack   : Natural;
      Defense  : Natural;
      Moves    : Positive;
      HP       : Positive;
      FP       : Positive;
      Cost     : Positive;
      Tech     : Tech_Kind;
      Ship     : Boolean;
      Capacity : Natural;
      Horse    : Boolean;
      Military : Boolean;
      Air      : Boolean := False;   --  flies over any terrain
      Fuel     : Natural := 0;       --  aircraft: turns before landing
   end record;

   type Unit_Table_Type is array (Unit_Kind) of Unit_Info;
   Unit_Table : constant Unit_Table_Type :=
     (Settlers  => (To_Name ("Settlers"), "Se", 0, 1, 1, 10, 1, 30,
                    No_Tech, False, 0, False, False, False, 0),
      Explorer  => (To_Name ("Explorer"), "Ex", 0, 1, 1, 10, 1, 20,
                    No_Tech, False, 0, False, False, False, 0),
      Caravan   => (To_Name ("Caravan"), "Cr", 0, 1, 1, 10, 1, 50,
                    Trade, False, 0, False, False, False, 0),
      Diplomat  => (To_Name ("Diplomat"), "Dp", 0, 1, 2, 10, 1, 30,
                    Writing, False, 0, False, False, False, 0),
      Spy       => (To_Name ("Spy"), "Sp", 0, 1, 3, 10, 1, 30,
                    Espionage, False, 0, False, False, False, 0),
      Warriors  => (To_Name ("Warriors"), "Wa", 1, 1, 1, 10, 1, 10,
                    No_Tech, False, 0, False, True, False, 0),
      Phalanx   => (To_Name ("Phalanx"), "Ph", 1, 2, 1, 10, 1, 20,
                    Bronze_Working, False, 0, False, True, False, 0),
      Archers   => (To_Name ("Archers"), "Ar", 3, 2, 1, 10, 1, 30,
                    Warrior_Code, False, 0, False, True, False, 0),
      Horsemen  => (To_Name ("Horsemen"), "Ho", 2, 1, 2, 10, 1, 20,
                    Horseback_Riding, False, 0, True, True, False, 0),
      Legion    => (To_Name ("Legion"), "Le", 4, 2, 1, 10, 1, 40,
                    Iron_Working, False, 0, False, True, False, 0),
      Chariot   => (To_Name ("Chariot"), "Ch", 3, 1, 2, 10, 1, 30,
                    The_Wheel, False, 0, True, True, False, 0),
      Catapult  => (To_Name ("Catapult"), "Ca", 6, 1, 1, 10, 1, 40,
                    Mathematics, False, 0, False, True, False, 0),
      Pikemen   => (To_Name ("Pikemen"), "Pi", 1, 2, 1, 10, 1, 20,
                    Feudalism, False, 0, False, True, False, 0),
      Knights   => (To_Name ("Knights"), "Kn", 4, 2, 2, 10, 1, 40,
                    Chivalry, False, 0, True, True, False, 0),
      Musketeers => (To_Name ("Musketeers"), "Mu", 3, 3, 1, 20, 1, 30,
                     Gunpowder, False, 0, False, True, False, 0),
      Cannon    => (To_Name ("Cannon"), "Cn", 8, 1, 1, 20, 1, 40,
                    Metallurgy, False, 0, False, True, False, 0),
      Riflemen  => (To_Name ("Riflemen"), "Ri", 5, 4, 1, 20, 1, 40,
                    Conscription, False, 0, False, True, False, 0),
      Artillery => (To_Name ("Artillery"), "At", 10, 1, 1, 20, 2, 50,
                    Machine_Tools, False, 0, False, True, False, 0),
      Armor     => (To_Name ("Armor"), "Am", 10, 5, 3, 30, 1, 80,
                    Automobile, False, 0, False, True, False, 0),
      Mech_Inf  => (To_Name ("Mech. Inf."), "MI", 6, 6, 3, 30, 1, 50,
                    Mass_Production, False, 0, False, True, False, 0),
      Trireme   => (To_Name ("Trireme"), "Tr", 1, 1, 3, 10, 1, 40,
                    Map_Making, True, 2, False, True, False, 0),
      Caravel   => (To_Name ("Caravel"), "Cv", 2, 1, 3, 10, 1, 40,
                    Navigation, True, 3, False, True, False, 0),
      Frigate   => (To_Name ("Frigate"), "Fr", 4, 2, 4, 20, 1, 50,
                    Magnetism, True, 2, False, True, False, 0),
      Ironclad  => (To_Name ("Ironclad"), "Ir", 4, 4, 4, 30, 1, 60,
                    Steam_Engine, True, 0, False, True, False, 0),
      Destroyer => (To_Name ("Destroyer"), "De", 4, 4, 6, 30, 1, 60,
                    Electricity, True, 0, False, True, False, 0),
      Transport => (To_Name ("Transport"), "Tp", 0, 3, 5, 30, 1, 50,
                    Industrialization, True, 8, False, False, False, 0),
      Battleship => (To_Name ("Battleship"), "Bs", 12, 12, 4, 40, 2, 160,
                     Steel, True, 0, False, True, False, 0),
      Carrier   => (To_Name ("Carrier"), "Cr", 1, 9, 5, 40, 2, 160,
                    Advanced_Flight, True, 8, False, True, False, 0),
      Fighter   => (To_Name ("Fighter"), "Fi", 4, 2, 10, 20, 2, 60,
                    Flight, False, 0, False, True, True, 1),
      Bomber    => (To_Name ("Bomber"), "Bo", 12, 1, 8, 20, 2, 120,
                    Advanced_Flight, False, 0, False, True, True, 2),
      Nuclear   => (To_Name ("Nuclear"), "Nu", 99, 0, 16, 10, 1, 160,
                    Rocketry, False, 0, False, True, True, 1));

   ------------------------------------------------------------------
   type Tech_Info is record
      Name : Name_String;
      Req1 : Tech_Kind;
      Req2 : Tech_Kind;
   end record;

   type Tech_Table_Type is array (Tech_Kind) of Tech_Info;
   Tech_Table : constant Tech_Table_Type :=
     (No_Tech           => (To_Name ("None"), No_Tech, No_Tech),
      Alphabet          => (To_Name ("Alphabet"), No_Tech, No_Tech),
      Bronze_Working    => (To_Name ("Bronze Working"), No_Tech, No_Tech),
      Ceremonial_Burial => (To_Name ("Ceremonial Burial"), No_Tech, No_Tech),
      Horseback_Riding  => (To_Name ("Horseback Riding"), No_Tech, No_Tech),
      Masonry           => (To_Name ("Masonry"), No_Tech, No_Tech),
      Pottery           => (To_Name ("Pottery"), No_Tech, No_Tech),
      Warrior_Code      => (To_Name ("Warrior Code"), No_Tech, No_Tech),
      Code_Of_Laws      => (To_Name ("Code of Laws"), Alphabet, No_Tech),
      Writing           => (To_Name ("Writing"), Alphabet, No_Tech),
      Currency          => (To_Name ("Currency"), Bronze_Working, No_Tech),
      Iron_Working      => (To_Name ("Iron Working"), Bronze_Working,
                            Warrior_Code),
      The_Wheel         => (To_Name ("The Wheel"), Horseback_Riding, No_Tech),
      Mysticism         => (To_Name ("Mysticism"), Ceremonial_Burial,
                            Alphabet),
      Map_Making        => (To_Name ("Map Making"), Alphabet, No_Tech),
      Mathematics       => (To_Name ("Mathematics"), Alphabet, Masonry),
      Monarchy          => (To_Name ("Monarchy"), Ceremonial_Burial,
                            Code_Of_Laws),
      Literacy          => (To_Name ("Literacy"), Writing, Code_Of_Laws),
      Trade             => (To_Name ("Trade"), Literacy, Pottery),
      Construction      => (To_Name ("Construction"), Pottery, Currency),
      Bridge_Building   => (To_Name ("Bridge Building"), Iron_Working,
                            Construction),
      Philosophy        => (To_Name ("Philosophy"), Mysticism, Literacy),
      Astronomy         => (To_Name ("Astronomy"), Mysticism, Mathematics),
      Seafaring         => (To_Name ("Seafaring"), Pottery, Map_Making),
      The_Republic      => (To_Name ("The Republic"), Code_Of_Laws,
                            Literacy),
      Feudalism         => (To_Name ("Feudalism"), Monarchy, Warrior_Code),
      Chivalry          => (To_Name ("Chivalry"), Feudalism,
                            Horseback_Riding),
      Monotheism        => (To_Name ("Monotheism"), Philosophy, Mysticism),
      Banking           => (To_Name ("Banking"), Trade, The_Republic),
      University        => (To_Name ("University"), Astronomy, Philosophy),
      Navigation        => (To_Name ("Navigation"), Seafaring, Astronomy),
      Physics           => (To_Name ("Physics"), Navigation, Literacy),
      Invention         => (To_Name ("Invention"), Literacy,
                            Bridge_Building),
      Gunpowder         => (To_Name ("Gunpowder"), Invention, Iron_Working),
      Magnetism         => (To_Name ("Magnetism"), Navigation, Physics),
      Metallurgy        => (To_Name ("Metallurgy"), Gunpowder, University),
      Theory_Of_Gravity => (To_Name ("Theory of Gravity"), Astronomy,
                            University),
      Economics         => (To_Name ("Economics"), Banking, University),
      Democracy         => (To_Name ("Democracy"), Banking, Invention),
      Conscription      => (To_Name ("Conscription"), Democracy, Metallurgy),
      Steam_Engine      => (To_Name ("Steam Engine"), Physics, Invention),
      Machine_Tools     => (To_Name ("Machine Tools"), Steam_Engine,
                            Conscription),
      Railroad          => (To_Name ("Railroad"), Steam_Engine,
                            Bridge_Building),
      Electricity       => (To_Name ("Electricity"), Metallurgy, Magnetism),
      Industrialization => (To_Name ("Industrialization"), Railroad,
                            Banking),
      Electronics       => (To_Name ("Electronics"), Electricity,
                            Industrialization),
      Space_Flight      => (To_Name ("Space Flight"), Computers, Rocketry),
      Espionage         => (To_Name ("Espionage"), Democracy, Economics),
      Steel             => (To_Name ("Steel"), Electricity,
                            Industrialization),
      The_Corporation   => (To_Name ("The Corporation"), Economics,
                            Industrialization),
      Refining          => (To_Name ("Refining"), The_Corporation,
                            Electricity),
      Flight            => (To_Name ("Flight"), Refining, Theory_Of_Gravity),
      Automobile        => (To_Name ("Automobile"), Refining, Steel),
      Advanced_Flight   => (To_Name ("Advanced Flight"), Flight,
                            Machine_Tools),
      Mass_Production   => (To_Name ("Mass Production"), Automobile,
                            The_Corporation),
      Computers         => (To_Name ("Computers"), Mass_Production,
                            Electronics),
      Rocketry          => (To_Name ("Rocketry"), Advanced_Flight,
                            Electronics),
      Nuclear_Fission   => (To_Name ("Nuclear Fission"), Steel, Electronics),
      Recycling         => (To_Name ("Recycling"), Mass_Production,
                            Democracy));

   ------------------------------------------------------------------
   type Building_Info is record
      Name   : Name_String;
      Cost   : Positive;
      Upkeep : Natural;
      Tech   : Tech_Kind;
      Needs  : Building_Kind;   --  prerequisite building (self = none)
      Help   : Name_String;
   end record;

   type Building_Table_Type is array (Building_Kind) of Building_Info;
   Building_Table : constant Building_Table_Type :=
     (Palace       => (To_Name ("Palace"), 100, 0, Masonry, Palace,
                       To_Name ("Capital: no corruption")),
      Barracks     => (To_Name ("Barracks"), 40, 1, No_Tech, Barracks,
                       To_Name ("Veteran units")),
      Granary      => (To_Name ("Granary"), 50, 1, Pottery, Granary,
                       To_Name ("Keep half food on grow")),
      Temple       => (To_Name ("Temple"), 40, 1, Ceremonial_Burial, Temple,
                       To_Name ("+2 content")),
      City_Walls   => (To_Name ("City Walls"), 60, 1, Masonry, City_Walls,
                       To_Name ("x3 defence vs land")),
      Library      => (To_Name ("Library"), 80, 1, Writing, Library,
                       To_Name ("+50% science")),
      Marketplace  => (To_Name ("Marketplace"), 80, 1, Currency, Marketplace,
                       To_Name ("+50% tax and luxury")),
      Courthouse   => (To_Name ("Courthouse"), 60, 1, Code_Of_Laws,
                       Courthouse, To_Name ("-50% corruption")),
      Harbour      => (To_Name ("Harbour"), 60, 1, Seafaring, Harbour,
                       To_Name ("+1 food on ocean")),
      Aqueduct     => (To_Name ("Aqueduct"), 80, 2, Construction, Aqueduct,
                       To_Name ("Allows size > 8")),
      Colosseum    => (To_Name ("Colosseum"), 70, 2, Construction, Colosseum,
                       To_Name ("+3 content")),
      Cathedral    => (To_Name ("Cathedral"), 120, 2, Monotheism, Cathedral,
                       To_Name ("+3 content")),
      University_B => (To_Name ("University"), 150, 3, University, Library,
                       To_Name ("+50% science")),
      Bank         => (To_Name ("Bank"), 120, 2, Banking, Marketplace,
                       To_Name ("+50% tax and luxury")),
      Factory      => (To_Name ("Factory"), 140, 3, Industrialization,
                       Factory, To_Name ("+50% shields")),
      Power_Plant  => (To_Name ("Power Plant"), 130, 3, Refining, Factory,
                       To_Name ("+25% shields (Factory)")),
      Mass_Transit => (To_Name ("Mass Transit"), 120, 2, Mass_Production,
                       Mass_Transit, To_Name ("No pollution from people")),
      Recycling_Center => (To_Name ("Recycling Center"), 140, 2, Recycling,
                           Recycling_Center,
                           To_Name ("-2/3 factory pollution")),
      SDI_Defense  => (To_Name ("SDI Defense"), 140, 4, Computers,
                       SDI_Defense, To_Name ("Stops nukes within 3")),
      Pyramids     => (To_Name ("Pyramids"), 180, 0, Bronze_Working,
                       Pyramids, To_Name ("+25% shields in city")),
      Colossus     => (To_Name ("Colossus"), 160, 0, Bronze_Working,
                       Colossus, To_Name ("+1 trade on ocean in city")),
      Hanging_Gardens => (To_Name ("Hanging Gardens"), 200, 0, Pottery,
                          Hanging_Gardens, To_Name ("+1 content all cities")),
      Great_Wall   => (To_Name ("Great Wall"), 200, 0, Construction,
                       Great_Wall, To_Name ("Walls in all cities")),
      Copernicus   => (To_Name ("Copernicus Observatory"), 240, 0, Astronomy,
                       Copernicus, To_Name ("+100% science in city")),
      Michelangelo => (To_Name ("Michelangelo's Chapel"), 300, 0,
                       Monotheism, Michelangelo,
                       To_Name ("Cathedral in all cities")),
      Magellan     => (To_Name ("Magellan's Expedition"), 250, 0, Navigation,
                       Magellan, To_Name ("+1 move for ships")),
      Newton_College => (To_Name ("Isaac Newton's College"), 300, 0,
                         Theory_Of_Gravity, Newton_College,
                         To_Name ("+100% science in city")),
      Hoover_Dam   => (To_Name ("Hoover Dam"), 400, 0, Electronics,
                       Hoover_Dam, To_Name ("+25% shields all cities")),
      Manhattan_Project => (To_Name ("Manhattan Project"), 600, 0,
                            Nuclear_Fission, Manhattan_Project,
                            To_Name ("Nukes for everyone")),
      Space_Colony => (To_Name ("Space Colony"), 1100, 0, Space_Flight,
                       Factory, To_Name ("Wins the game!")));

   ------------------------------------------------------------------
   type Gov_Info is record
      Name          : Name_String;
      Tech          : Tech_Kind;
      Max_Rate      : Natural;   --  tens of percent
      Free_Units    : Natural;   --  per city
      Corruption    : Natural;   --  percent per tile distance to capital
      Tile_Penalty  : Boolean;   --  -1 on yields above 2
      Trade_Bonus   : Boolean;   --  +1 trade on tiles with trade
      Settler_Food  : Natural;
      Martial_Law   : Boolean;
      War_Unhappy   : Natural;   --  unhappy per aggressive unit
   end record;

   type Gov_Table_Type is array (Government_Kind) of Gov_Info;
   Gov_Table : constant Gov_Table_Type :=
     (Anarchy   => (To_Name ("Anarchy"), No_Tech, 0, 2, 6, True, False,
                    1, True, 0),
      Despotism => (To_Name ("Despotism"), No_Tech, 6, 3, 4, True, False,
                    1, True, 0),
      Monarchy  => (To_Name ("Monarchy"), Monarchy, 7, 3, 3, False, False,
                    1, True, 0),
      Republic  => (To_Name ("Republic"), The_Republic, 8, 0, 2, False, True,
                    2, False, 1),
      Democracy => (To_Name ("Democracy"), Democracy, 9, 0, 1, False, True,
                    2, False, 2));

   ------------------------------------------------------------------
   Num_Civs : constant := 10;                 --  playable civilizations
   Barbarian_Civ : constant := Num_Civs + 1;
   subtype Civ_Index is Positive range 1 .. Num_Civs;
   subtype Any_Civ_Index is Positive range 1 .. Barbarian_Civ;
   Names_Per_Civ : constant := 16;
   type Name_List is array (1 .. Names_Per_Civ) of Name_String;

   type Civ_Info is record
      Name   : Name_String;   --  plural, e.g. "Romans"
      Adj    : Name_String;   --  adjective, e.g. "Roman"
      Cities : Name_List;
   end record;

   type Civ_Table_Type is array (Any_Civ_Index) of Civ_Info;
   function Civ (I : Any_Civ_Index) return Civ_Info;

   --  Display colour of each player slot
   type RGB is record
      R, G, B : Float;
   end record;
   type Color_Table_Type is array (Player_Index) of RGB;
   Player_Colors : constant Color_Table_Type :=
     ((1.0, 1.0, 1.0),     --  white  (human)
      (0.90, 0.15, 0.15),  --  red
      (0.95, 0.85, 0.10),  --  yellow
      (0.20, 0.85, 0.95),  --  cyan
      (0.90, 0.30, 0.90),  --  magenta
      (1.00, 0.55, 0.10),  --  orange
      (0.55, 0.45, 0.95),  --  violet
      (0.30, 0.08, 0.08)); --  barbarians: dark red

   --  Work turns for settlers on a terrain
   function Work_Turns (T : Terrain_Kind; O : Order_Kind) return Natural;

end Rules;
