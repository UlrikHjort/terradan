--  Map generation and new game creation.

with Civ_Types; use Civ_Types;

package Setup is

   procedure New_Game
     (Human_Civ  : Positive;
      Num_AI     : Positive;
      Difficulty : Natural;
      Seed       : Integer := 0);   --  0 = random

end Setup;
