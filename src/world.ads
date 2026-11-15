-- ***************************************************************************
--                            Ada Empires - World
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

--  The global game state plus low level helpers on it.

with Civ_Types; use Civ_Types;

package World is

   G : Game_State;

   ------------------------------------------------------------------
   --  Geometry (the map wraps east-west)
   ------------------------------------------------------------------
   function Wrap_X (X : Integer) return Integer;
   function On_Map (Y : Integer) return Boolean;
   function Delta_X (X1, X2 : Integer) return Integer;  --  shortest signed
   function Dist (X1, Y1, X2, Y2 : Integer) return Natural;
   function Dist_Sq (X1, Y1, X2, Y2 : Integer) return Natural;
   function Is_Land (X, Y : Integer) return Boolean;
   function Is_Coastal (X, Y : Integer) return Boolean;   --  next to ocean
   function Next_To_Land (X, Y : Integer) return Boolean;
   function Has_Water_Access (X, Y : Integer) return Boolean; --  irrigation

   ------------------------------------------------------------------
   --  Players
   ------------------------------------------------------------------
   function Civ_Name (P : Player_Id) return String;
   function Civ_Adj (P : Player_Id) return String;
   function Has_Tech (P : Player_Id; T : Tech_Kind) return Boolean;
   function At_War (P, Q : Player_Id) return Boolean;
   function Known_Count (P : Player_Index) return Natural;
   function Is_Alive (P : Player_Id) return Boolean;

   ------------------------------------------------------------------
   --  Units
   ------------------------------------------------------------------
   function Create_Unit
     (Owner : Player_Index; Kind : Unit_Kind; X, Y : Integer;
      Home : City_Id := No_City) return Unit_Id;
   procedure Kill_Unit (U : Unit_Id);
   procedure Place (U : Unit_Id; X, Y : Integer);
   function Full_Moves (U : Unit_Id) return Integer;
   function Max_HP (K : Unit_Kind) return Integer;
   function Is_Ship (U : Unit_Id) return Boolean;
   function Is_Air (U : Unit_Id) return Boolean;
   --  Ship kind K can carry units of kind C (carriers take aircraft only).
   function Carries (K, C : Unit_Kind) return Boolean;
   function Is_Land_Transport (K : Unit_Kind) return Boolean;
   function Is_Military (U : Unit_Id) return Boolean;
   function Tile_Owner (X, Y : Integer) return Player_Id;
   function Units_On (X, Y : Integer) return Natural;
   function Cargo_Count (Ship : Unit_Id) return Natural;
   function Free_Ship_At (P : Player_Index; X, Y : Integer;
                          For_Air : Boolean := False) return Unit_Id;
   --  Aircraft at an airfield (own city or carrier) refuel there.
   function At_Base (U : Unit_Id) return Boolean;
   function Unit_Name (U : Unit_Id) return String;
   function Move_Cost (U : Unit_Id; FX, FY, TX, TY : Integer) return Integer;
   function Terrain_Ok (U : Unit_Id; X, Y : Integer) return Boolean;
   function Unit_Count (P : Player_Index) return Natural;
   function Supported_Count (C : City_Id) return Natural;

   ------------------------------------------------------------------
   --  Cities
   ------------------------------------------------------------------
   function Create_City (Owner : Player_Index; X, Y : Integer) return City_Id;
   procedure Remove_City (C : City_Id);
   function City_At (X, Y : Integer) return City_Id;
   function City_Name (C : City_Id) return String;
   function Capital (P : Player_Id) return City_Id;
   function City_Count (P : Player_Id) return Natural;
   function Has_Building (C : City_Id; B : Building_Kind) return Boolean;
   function Owns_Wonder (P : Player_Id; W : Wonder_Kind) return Boolean;
   function Wonder_Available (W : Wonder_Kind) return Boolean;
   function Nearest_City
     (P : Player_Id; X, Y : Integer) return City_Id;   --  own city
   function City_Tile_X (C : City_Id; I : Positive) return Integer;
   function City_Tile_Y (C : City_Id; I : Positive) return Integer;
   function Total_Citizens (P : Player_Id) return Natural;

   ------------------------------------------------------------------
   --  Visibility
   ------------------------------------------------------------------
   procedure Reveal (P : Player_Index; X, Y, R : Integer);
   procedure Update_Visibility (P : Player_Index);
   function Visible (P : Player_Index; X, Y : Integer) return Boolean;
   function Explored (P : Player_Index; X, Y : Integer) return Boolean;
   procedure Make_Contact (P, Q : Player_Index);

   ------------------------------------------------------------------
   --  Messages for the human player
   ------------------------------------------------------------------
   procedure Message (P : Player_Id; Text : String);
   function Message_Count return Natural;
   function Get_Message (I : Positive) return String;  --  1 = newest
   procedure Clear_Messages;

   function Year_String (Turn : Natural) return String;
   function Year_Of (Turn : Natural) return Integer;
   Last_Turn : constant := 400;

end World;
