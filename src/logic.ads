--  Game rules in action: cities, research, movement, combat, settlers.

with Civ_Types; use Civ_Types;
with Rules; use Rules;

package Logic is

   ------------------------------------------------------------------
   --  Callbacks so the rules can talk to the human through the UI.
   ------------------------------------------------------------------
   type Ask_Func is access function (Question : String) return Boolean;
   type Notify_Proc is access procedure (Text : String);
   Ask_Human    : Ask_Func := null;
   Notify_Human : Notify_Proc := null;   --  important popups

   procedure Notify (Text : String);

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
   procedure Assign_Workers (C : City_Id);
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
      Need_War, Zoc_Blocked, Bad_Terrain);

   function Move (U : Unit_Id; NX, NY : Integer) return Move_Result;
   function Attack_Value (A : Unit_Id) return Float;
   function Defense_Value (D, A : Unit_Id) return Float;
   function Best_Defender (X, Y : Integer; A : Unit_Id) return Unit_Id;
   function Win_Chance (A, D : Unit_Id) return Float;
   function Can_Attack_Tile (U : Unit_Id; X, Y : Integer) return Boolean;
   function Enemy_Adjacent (P : Player_Index; X, Y : Integer) return Boolean;

   ------------------------------------------------------------------
   --  Settlers and orders
   ------------------------------------------------------------------
   function Can_Found (U : Unit_Id) return Boolean;
   procedure Found_City (U : Unit_Id);
   function Can_Work (U : Unit_Id; O : Work_Order) return Boolean;
   procedure Start_Work (U : Unit_Id; O : Work_Order);
   procedure Fortify (U : Unit_Id);
   procedure Disband (U : Unit_Id);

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
   function Strength (P : Player_Index) return Natural;
   function Score (P : Player_Index) return Natural;

end Logic;
