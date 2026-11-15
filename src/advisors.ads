--  The council of advisors: plain-language advice about the state of the
--  human player's empire, computed from the game state.

with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Containers.Vectors;
with Civ_Types; use Civ_Types;

package Advisors is

   type Topic is (Domestic, Military, Science, Foreign, Environment);

   type Advice is record
      About  : Topic;
      Text   : Unbounded_String;
      Urgent : Boolean := False;
   end record;

   package Advice_Vectors is new Ada.Containers.Vectors (Positive, Advice);

   function Title (T : Topic) return String;

   --  All current advice for player P, most urgent first within a topic.
   function Council (P : Player_Index) return Advice_Vectors.Vector;

   --  The single most pressing piece of advice, or "" if all is well.
   function Most_Urgent (P : Player_Index) return String;

end Advisors;
