-- ***************************************************************************
--                            Ada Empires - Setup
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
