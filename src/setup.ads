--  Map generation and new game creation.

with Civ_Types; use Civ_Types;

package Setup is

   type Map_Size is (Small, Normal, Large);
   type Land_Amount is (Sparse, Average, Abundant);
   type Map_Style is (Continents, Islands, Pangaea);

   type Game_Options is record
      Human_Civ  : Positive := 1;
      Num_AI     : Positive := 4;
      Difficulty : Natural := 1;
      Size       : Map_Size := Normal;
      Land       : Land_Amount := Average;
      Style      : Map_Style := Continents;
      Barbarians : Boolean := True;
      Seed       : Integer := 0;     --  0 = random
   end record;

   procedure New_Game (Opt : Game_Options);

   procedure New_Game
     (Human_Civ  : Positive;
      Num_AI     : Positive;
      Difficulty : Natural;
      Seed       : Integer := 0);

end Setup;
