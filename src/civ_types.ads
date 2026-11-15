-- ***************************************************************************
--                          Ada Empires - Civ_Types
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

--  Core types shared by the whole game.

package Civ_Types is

   --  Arrays are sized for the largest map; the actual size is chosen
   --  when a game starts (see Map_W / Map_H, kept in sync with Game_State).
   Max_W : constant := 100;
   Max_H : constant := 64;
   Map_W : Integer := 80;
   Map_H : Integer := 50;

   type Terrain_Kind is
     (Ocean, Grassland, Plains, Desert, Tundra, Arctic,
      Forest, Jungle, Swamp, Hills, Mountains);

   Max_Players : constant := 8;
   subtype Player_Id is Natural range 0 .. Max_Players;
   No_Player : constant Player_Id := 0;
   subtype Player_Index is Player_Id range 1 .. Max_Players;
   Human : constant Player_Index := 1;
   Last_Civ_Player : constant Player_Index := 7;   --  1 .. 7 are civs
   Barbarian : constant Player_Index := 8;

   Max_Units : constant := 2000;
   subtype Unit_Id is Natural range 0 .. Max_Units;
   No_Unit : constant Unit_Id := 0;
   subtype Unit_Index is Unit_Id range 1 .. Max_Units;

   Max_Cities : constant := 300;
   subtype City_Id is Natural range 0 .. Max_Cities;
   No_City : constant City_Id := 0;
   subtype City_Index is City_Id range 1 .. Max_Cities;

   type Unit_Kind is
     (Settlers, Explorer, Caravan, Diplomat, Spy, Warriors, Phalanx, Archers, Horsemen, Legion,
      Chariot, Catapult, Pikemen, Knights, Musketeers, Cannon, Riflemen,
      Artillery, Armor, Mech_Inf,
      Trireme, Caravel, Frigate, Ironclad, Destroyer, Transport, Battleship,
      Carrier,
      Fighter, Bomber, Nuclear);
   subtype Ship_Kind is Unit_Kind range Trireme .. Carrier;
   subtype Air_Kind is Unit_Kind range Fighter .. Nuclear;

   type Tech_Kind is
     (No_Tech,
      Alphabet, Bronze_Working, Ceremonial_Burial, Horseback_Riding,
      Masonry, Pottery, Warrior_Code,
      Code_Of_Laws, Writing, Currency, Iron_Working, The_Wheel, Mysticism,
      Map_Making, Mathematics, Monarchy, Literacy, Trade, Construction,
      Bridge_Building, Philosophy, Astronomy, Seafaring, The_Republic,
      Feudalism, Chivalry, Monotheism, Banking, University, Navigation,
      Physics, Invention, Gunpowder, Magnetism, Metallurgy,
      Theory_Of_Gravity, Economics, Democracy, Conscription, Steam_Engine,
      Machine_Tools, Railroad, Electricity, Industrialization, Electronics,
      Space_Flight, Espionage,
      Steel, The_Corporation, Refining, Flight, Automobile, Advanced_Flight,
      Mass_Production, Computers, Rocketry, Nuclear_Fission, Recycling);
   subtype Real_Tech is Tech_Kind range Alphabet .. Tech_Kind'Last;

   type Building_Kind is
     (Palace, Barracks, Granary, Temple, City_Walls, Library, Marketplace,
      Courthouse, Harbour, Aqueduct, Colosseum, Cathedral, University_B,
      Bank, Factory, Power_Plant, Mass_Transit, Recycling_Center, SDI_Defense,
      Pyramids, Colossus, Hanging_Gardens, Great_Wall, Copernicus,
      Michelangelo, Magellan, Newton_College, Hoover_Dam, Manhattan_Project,
      Space_Colony);
   subtype Wonder_Kind is Building_Kind range Pyramids .. Space_Colony;

   type Government_Kind is (Anarchy, Despotism, Monarchy, Republic, Democracy);

   type Order_Kind is
     (No_Order, Fortified, Sentry, Build_Road, Build_Railroad,
      Build_Irrigation, Build_Mine, Clean_Up,
      Go_To, Explore, Auto_Work);
   subtype Work_Order is Order_Kind range Build_Road .. Clean_Up;

   type Relation_Kind is (No_Contact, Peace, Ceasefire, War);

   type AI_Task_Kind is
     (Task_None, Task_Settle, Task_Defend, Task_Attack, Task_Explore,
      Task_Work, Task_Ferry, Task_Trade);

   type Focus_Kind is (Balanced, Food_Focus, Shield_Focus, Trade_Focus);

   type Production is record
      Is_Unit  : Boolean := True;
      Unit     : Unit_Kind := Warriors;
      Building : Building_Kind := Barracks;
   end record;

   Name_Len : constant := 24;
   subtype Name_String is String (1 .. Name_Len);
   function To_Name (S : String) return Name_String;
   function Img (N : Name_String) return String;
   function Img (N : Integer) return String;

   ------------------------------------------------------------------
   --  City radius ("fat cross"), index 1 is the city centre.
   ------------------------------------------------------------------
   Num_Radius : constant := 21;
   type Offset is record
      DX, DY : Integer;
   end record;
   type Offset_Array is array (1 .. Num_Radius) of Offset;
   City_Offsets : constant Offset_Array :=
     ((0, 0),
      (-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1),
      (-2, -1), (-2, 0), (-2, 1), (2, -1), (2, 0), (2, 1),
      (-1, -2), (0, -2), (1, -2), (-1, 2), (0, 2), (1, 2));

   type Dir_Array is array (1 .. 8) of Integer;
   Dir_DX : constant Dir_Array := (-1, 0, 1, -1, 1, -1, 0, 1);
   Dir_DY : constant Dir_Array := (-1, -1, -1, 0, 0, 1, 1, 1);

   ------------------------------------------------------------------
   --  Game records
   ------------------------------------------------------------------
   type Tile_Rec is record
      Terrain    : Terrain_Kind := Ocean;
      Special    : Boolean := False;
      River      : Boolean := False;
      Road       : Boolean := False;
      Railroad   : Boolean := False;
      Irrigation : Boolean := False;
      Mine       : Boolean := False;
      Hut        : Boolean := False;
      Pollution  : Boolean := False;
      City       : City_Id := No_City;
      Units      : Unit_Id := No_Unit;   --  head of the stack list
      Worked_By  : City_Id := No_City;
      Continent  : Natural := 0;
   end record;

   type Map_Array is array (0 .. Max_W - 1, 0 .. Max_H - 1) of Tile_Rec;
   type Bool_Map is array (0 .. Max_W - 1, 0 .. Max_H - 1) of Boolean;
   pragma Pack (Bool_Map);

   type Unit_Rec is record
      Alive      : Boolean := False;
      Kind       : Unit_Kind := Warriors;
      Owner      : Player_Id := No_Player;
      X, Y       : Integer := 0;
      Moves      : Integer := 0;          --  in thirds of a move
      HP         : Integer := 10;
      Veteran    : Boolean := False;
      Order      : Order_Kind := No_Order;
      Work_Left  : Integer := 0;
      Goto_X     : Integer := 0;
      Goto_Y     : Integer := 0;
      Home       : City_Id := No_City;
      Carried_By : Unit_Id := No_Unit;
      Next       : Unit_Id := No_Unit;    --  next unit on the same tile
      Job       : AI_Task_Kind := Task_None;
      Target_X   : Integer := 0;
      Target_Y   : Integer := 0;
      Wait_Turns : Natural := 0;
      Done       : Boolean := False;      --  human pressed "skip"
      Sea_Target : Boolean := False;      --  AI: target is overseas
      Fuel_Used  : Natural := 0;          --  aircraft: turns away from base
   end record;

   type Worked_Array is array (1 .. Num_Radius) of Boolean;
   Max_Routes : constant := 3;
   type Route_Array is array (1 .. Max_Routes) of City_Id;
   Max_Queue : constant := 6;
   type Queue_Array is array (1 .. Max_Queue) of Production;
   type Flag_Array is array (Player_Index) of Boolean;
   type Building_Set is array (Building_Kind) of Boolean;

   type City_Rec is record
      Alive        : Boolean := False;
      Name         : Name_String := (others => ' ');
      Owner        : Player_Id := No_Player;
      X, Y         : Integer := 0;
      Size         : Natural := 1;
      Food         : Integer := 0;
      Shields      : Integer := 0;
      Prod         : Production;
      Buildings    : Building_Set := (others => False);
      Worked       : Worked_Array := (others => False);
      Entertainers : Natural := 0;
      Focus        : Focus_Kind := Balanced;
      Disorder     : Boolean := False;
      Needs_Choice : Boolean := False;
      Founded      : Natural := 0;
      Bought       : Boolean := False;
      Routes       : Route_Array := (others => No_City);
      Manual       : Boolean := False;   --  tiles chosen by the player
      Queue        : Queue_Array;        --  what to build next
      Queue_Len    : Natural := 0;
      Celebrating  : Boolean := False;   --  "We Love the King Day"
      Stolen       : Flag_Array := (others => False);  --  tech stolen by
   end record;

   type Tech_Set is array (Tech_Kind) of Boolean;
   type Relation_Array is array (Player_Index) of Relation_Kind;
   type Counter_Array is array (Player_Index) of Natural;
   type Attitude_Array is array (Player_Index) of Integer;

   type Player_Rec is record
      Alive         : Boolean := False;
      Is_Human      : Boolean := False;
      Civ           : Natural := 1;
      Gold          : Integer := 50;
      Bulbs         : Integer := 0;
      Researching   : Tech_Kind := No_Tech;
      Techs         : Tech_Set := (others => False);
      Future_Techs  : Natural := 0;
      Tax           : Natural := 4;          --  tens of percent
      Lux           : Natural := 0;
      Gov           : Government_Kind := Despotism;
      Target_Gov    : Government_Kind := Despotism;
      Anarchy_Turns : Natural := 0;
      Relations     : Relation_Array := (others => No_Contact);
      Relation_Age  : Counter_Array := (others => 0);
      Attitude      : Attitude_Array := (others => 0);  --  -100 .. 100
      Last_Contact  : Counter_Array := (others => 0);
      Embassy       : Flag_Array := (others => False);   --  turn of last
                                                        --  AI initiative
      Aggression    : Natural := 1;
      Explored      : Bool_Map := (others => (others => False));
      Visible       : Bool_Map := (others => (others => False));
      Next_Name     : Natural := 1;
   end record;

   type Unit_Array is array (Unit_Index) of Unit_Rec;
   type City_Array is array (City_Index) of City_Rec;
   type Player_Array is array (Player_Index) of Player_Rec;
   type Wonder_Array is array (Wonder_Kind) of City_Id;

   --  Per-turn statistics for the history graph.
   History_Turns : constant := 401;
   type Metric_Kind is (Score_M, Techs_M, Military_M, Cities_M);
   type History_Array is
     array (0 .. History_Turns - 1, Player_Index, Metric_Kind) of Natural;

   type Game_State is record
      Map         : Map_Array;
      Units       : Unit_Array;
      Cities      : City_Array;
      Players     : Player_Array;
      Num_Players : Player_Index := 4;
      Turn        : Natural := 0;
      Wonders     : Wonder_Array := (others => No_City);
      Difficulty  : Natural := 1;   --  0 easy, 1 normal, 2 hard
      Game_Over   : Boolean := False;
      Seed        : Integer := 0;
      Width       : Integer := 80;
      Height      : Integer := 50;
      Barbarians  : Boolean := True;
      Space_Winner : Player_Id := No_Player;
      Warming     : Natural := 0;    --  global warming meter (0 .. 100)
      Warmings    : Natural := 0;    --  times the climate changed
      Nukes_Used  : Natural := 0;
      History     : History_Array := (others => (others => (others => 0)));
   end record;

end Civ_Types;
