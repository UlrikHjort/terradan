package Rng is
   procedure Reset (Seed : Integer);
   procedure Reset_Random;
   function Uniform return Float;                       --  [0, 1)
   function Range_Int (Lo, Hi : Integer) return Integer; --  inclusive
   function Chance (Percent : Natural) return Boolean;
end Rng;
