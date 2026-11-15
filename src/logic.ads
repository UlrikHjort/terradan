-- ***************************************************************************
--                            Ada Empires - Logic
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

--  Game rules in action: cities, research, movement, combat, settlers.

with Civ_Types; use Civ_Types;
with Rules; use Rules;

package Logic is

   ------------------------------------------------------------------
   --  Callbacks so the rules can talk to the human through the UI.
   ------------------------------------------------------------------
   type Ask_Func is access function (Question : String) return Boolean;

   --  Human caravan arriving at a city: 0 = keep moving, 1 = establish a
   --  trade route, 2 = help build a wonder.
   type Caravan_Func is access function
     (U : Unit_Id; C : City_Id; Can_Route, Can_Wonder : Boolean)
      return Natural;
   Caravan_Choice : Caravan_Func := null;
   type Notify_Proc is access procedure (Text : String);

   --  Diplomats and spies
   type Spy_Action is
     (Act_Embassy, Act_Investigate, Act_Steal, Act_Sabotage, Act_Incite);
   --  Human diplomat arriving at a foreign city: 0 = cancel, otherwise
   --  Spy_Action'Pos + 1.
   type Diplomat_Func is access function (U : Unit_Id; C : City_Id)
     return Natural;
   Diplomat_Choice : Diplomat_Func := null;
   Ask_Human    : Ask_Func := null;
   Notify_Human : Notify_Proc := null;   --  important popups

   procedure Notify (Text : String);

   --  Statistics for the test harness (not saved).
   Stat_Attacks, Stat_Attack_Wins, Stat_Captures, Stat_Wars : Natural := 0;
   Stat_Missions : array (Spy_Action) of Natural := (others => 0);

   ------------------------------------------------------------------
   --  Cities
   ------------------------------------------------------------------
   type City_Stats is record
      Food, Food_Upkeep, Food_Surplus       : Integer := 0;
      Shields, Shield_Upkeep, Shield_Surplus : Integer := 0;
      Trade, Corruption, Tax, Lux, Sci      : Integer := 0;
      Happy, Content, Unhappy, Entertainers : Integer := 0;
      Disorder                              : Boolean := False;
      Supported, Free_Units                 : Integer := 0;
      Building_Upkeep                       : Integer := 0;
   end record;

   function Tile_Yield
     (X, Y : Integer; P : Player_Id; C : City_Id) return Yield;
   function Compute (C : City_Id) return City_Stats;
   procedure Assign_Workers (C : City_Id);   --  automatic; clears Manual
   function Tile_Available (C : City_Id; I : Positive) return Boolean;
   --  Player clicks tile I of city C: toggle worker / entertainer.
   --  Clicking the centre (I = 1) returns the city to automatic.
   procedure Toggle_Tile (C : City_Id; I : Positive);
   function Food_Box (Size : Natural) return Natural;
   function Max_Size (C : City_Id) return Natural;
   function Content_Base (P : Player_Index) return Integer;

   function Obsolete (P : Player_Id; K : Unit_Kind) return Boolean;
   function Can_Build_Unit (C : City_Id; K : Unit_Kind) return Boolean;
   function Can_Build (C : City_Id; B : Building_Kind) return Boolean;
   function Valid_Production (C : City_Id; Pr : Production) return Boolean;
   function Prod_Cost (C : City_Id; Pr : Production) return Positive;
   function Prod_Name (Pr : Production) return String;
   function Buy_Cost (C : City_Id) return Natural;
   function Buy (C : City_Id) return Boolean;
   function Turns_To_Complete (C : City_Id) return Integer;
   function Turns_To_Grow (C : City_Id) return Integer;
   procedure Set_Production (C : City_Id; Pr : Production);

   --  Build queue: items start automatically when production completes.
   procedure Queue_Add (C : City_Id; Pr : Production);
   procedure Queue_Clear (C : City_Id);
   --  Celebration ("We Love the King Day") status for the next turn.
   function Would_Celebrate (C : City_Id; S : City_Stats) return Boolean;

   ------------------------------------------------------------------
   --  Science and government
   ------------------------------------------------------------------
   function Tech_Cost (P : Player_Index) return Positive;
   function Can_Research (P : Player_Index; T : Tech_Kind) return Boolean;
   function Any_Research (P : Player_Index) return Boolean;
   procedure Gain_Tech (P : Player_Index; T : Tech_Kind);
   function Research_Income (P : Player_Index) return Integer;
   function Gold_Income (P : Player_Index) return Integer;
   function Can_Use_Gov (P : Player_Index; Gov : Government_Kind)
     return Boolean;
   procedure Start_Revolution (P : Player_Index; Target : Government_Kind);
   procedure Clamp_Rates (P : Player_Index);

   ------------------------------------------------------------------
   --  Movement and combat
   ------------------------------------------------------------------
   type Move_Result is
     (Moved, Attacked_Won, Attacked_Lost, Captured, Blocked, No_Moves,
      Need_War, Zoc_Blocked, Bad_Terrain, Trade_Done, Spy_Done, Nuked);

   function Move (U : Unit_Id; NX, NY : Integer) return Move_Result;
   function Attack_Value (A : Unit_Id) return Float;
   function Defense_Value (D, A : Unit_Id) return Float;
   function Best_Defender (X, Y : Integer; A : Unit_Id) return Unit_Id;
   function Win_Chance (A, D : Unit_Id) return Float;
   function Can_Attack_Tile (U : Unit_Id; X, Y : Integer) return Boolean;
   function Enemy_Adjacent (P : Player_Index; X, Y : Integer) return Boolean;
   --  Only aircraft in flight on the tile (they can be hit by fighters only)
   function Aloft (X, Y : Integer) return Boolean;
   --  A foreign SDI Defense within range of (X, Y), or No_City.
   function SDI_Protects (P : Player_Index; X, Y : Integer) return City_Id;

   ------------------------------------------------------------------
   --  Pollution and global warming
   ------------------------------------------------------------------
   Safe_Pollution : constant := 12;  --  polluted tiles the planet absorbs
   function Pollution_Chance (C : City_Id) return Natural;   --  % per turn
   function Polluted_Tiles return Natural;
   function Warming_Trend return Integer;    --  meter change per turn
   procedure End_Round;                      --  once per turn, all players

   ------------------------------------------------------------------
   --  Settlers and orders
   ------------------------------------------------------------------
   function Can_Found (U : Unit_Id) return Boolean;
   procedure Found_City (U : Unit_Id);
   function Can_Work (U : Unit_Id; O : Work_Order) return Boolean;

   --  Upgrading obsolete units in a city for gold
   function Upgrade_Target (P : Player_Id; K : Unit_Kind) return Unit_Kind;
   function Upgrade_Cost (U : Unit_Id) return Natural;
   function Can_Upgrade (U : Unit_Id) return Boolean;
   procedure Upgrade (U : Unit_Id);
   procedure Start_Work (U : Unit_Id; O : Work_Order);
   procedure Fortify (U : Unit_Id);

   --  Caravans and trade routes
   function Base_Trade (C : City_Id) return Integer;
   function Route_Trade (C, Partner : City_Id) return Integer;
   function Route_Count (C : City_Id) return Natural;
   function Can_Trade_Route (U : Unit_Id; T : City_Id) return Boolean;
   function Route_Bonus (U : Unit_Id; T : City_Id) return Integer;
   procedure Establish_Route (U : Unit_Id; T : City_Id);
   function Can_Help_Wonder (U : Unit_Id; T : City_Id) return Boolean;
   procedure Help_Wonder (U : Unit_Id; T : City_Id);
   --  Offer the human the caravan choices for city T; True if consumed.
   function Caravan_Arrives (U : Unit_Id; T : City_Id) return Boolean;
   procedure Disband (U : Unit_Id);

   function Can_Spy (U : Unit_Id; C : City_Id; A : Spy_Action)
     return Boolean;
   function Spy_Odds (U : Unit_Id; C : City_Id) return Natural;  --  %
   function Incite_Cost (C : City_Id) return Natural;
   function City_Report (C : City_Id) return String;
   procedure Spy_Act (U : Unit_Id; C : City_Id; A : Spy_Action);
   function Diplomat_Arrives (U : Unit_Id; C : City_Id) return Boolean;

   --  Move along a path towards (Tx, Ty) while moves remain.
   type Path_Status is (Arrived, Underway, Stuck);
   function Move_Towards (U : Unit_Id; Tx, Ty : Integer;
                          Known_Only : Boolean := False) return Path_Status;
   procedure Do_Goto (U : Unit_Id);
   function Explore_Step (U : Unit_Id) return Boolean;  --  False = done
   procedure Auto_Work_Step (U : Unit_Id);
   procedure Run_Orders (P : Player_Index);
   function Needs_Orders (U : Unit_Id) return Boolean;

   ------------------------------------------------------------------
   --  Turns, diplomacy, scoring
   ------------------------------------------------------------------
   procedure Begin_Turn (P : Player_Index);
   procedure Check_Player (P : Player_Index);
   procedure Declare_War (P, Q : Player_Index);
   procedure Make_Peace (P, Q : Player_Index);
   procedure Make_Ceasefire (P, Q : Player_Index);
   --  How P feels about Q, clamped to -100 .. 100.
   procedure Change_Attitude (P, Q : Player_Index; Delta_V : Integer);
   function Strength (P : Player_Index) return Natural;
   function Score (P : Player_Index) return Natural;

end Logic;
