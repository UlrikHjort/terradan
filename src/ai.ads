--  Computer opponents.

with Civ_Types; use Civ_Types;

package AI is

   procedure Play_Turn (P : Player_Index);

   procedure Choose_Research (P : Player_Index);

   --  Would AI player P accept peace with Q?
   function Accepts_Peace (P, Q : Player_Index) return Boolean;

   --  How the AI feels about the human (for the diplomacy screen)
   function Attitude (P : Player_Index) return String;

end AI;
