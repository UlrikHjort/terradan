--  Computer opponents.

with Civ_Types; use Civ_Types;

package AI is

   procedure Play_Turn (P : Player_Index);

   procedure Choose_Research (P : Player_Index);

   --  Sail a ship with passengers towards their target and put them
   --  ashore (used by the AI ferries and by barbarian raiders).
   procedure Sail_And_Land (Ship : Unit_Id);

   --  Would AI player P accept peace with Q?
   function Accepts_Peace (P, Q : Player_Index) return Boolean;

   --  How the AI feels about the human (for the diplomacy screen)
   function Attitude (P : Player_Index) return String;

end AI;
