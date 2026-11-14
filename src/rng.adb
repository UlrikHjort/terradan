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
