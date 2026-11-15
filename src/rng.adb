-- ***************************************************************************
--                             Ada Empires - Rng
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

with Ada.Numerics.Float_Random;

package body Rng is
   package FR renames Ada.Numerics.Float_Random;
   Gen : FR.Generator;

   procedure Reset (Seed : Integer) is
   begin
      FR.Reset (Gen, Seed);
   end Reset;

   procedure Reset_Random is
   begin
      FR.Reset (Gen);
   end Reset_Random;

   function Uniform return Float is
      F : Float := FR.Random (Gen);
   begin
      if F >= 1.0 then
         F := 0.999_999;
      end if;
      return F;
   end Uniform;

   function Range_Int (Lo, Hi : Integer) return Integer is
   begin
      if Hi <= Lo then
         return Lo;
      end if;
      return Lo + Integer (Float'Floor (Uniform * Float (Hi - Lo + 1)));
   end Range_Int;

   function Chance (Percent : Natural) return Boolean is
   begin
      return Uniform * 100.0 < Float (Percent);
   end Chance;
end Rng;
