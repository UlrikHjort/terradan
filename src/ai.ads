--  Computer opponents.

with Civ_Types; use Civ_Types;

package AI is

   procedure Play_Turn (P : Player_Index);

   procedure Choose_Research (P : Player_Index);

   --  Sail a ship with passengers towards their target and put them
   --  ashore (used by the AI ferries and by barbarian raiders).
   procedure Sail_And_Land (Ship : Unit_Id);

   --  Negotiation: P is the computer player being asked, Q the other side.
   function Accepts_Peace (P, Q : Player_Index) return Boolean;
   function Accepts_Ceasefire (P, Q : Player_Index) return Boolean;
   --  P gives Give and receives Get.
   function Accepts_Trade (P, Q : Player_Index; Give, Get : Tech_Kind)
     return Boolean;
   --  Q demands Gold (or Tech, if /= No_Tech) from P.
   function Pays_Tribute (P, Q : Player_Index; Gold : Natural;
                          Tech : Tech_Kind) return Boolean;
   procedure Receive_Gift (P, From : Player_Index; Gold : Natural;
                           Tech : Tech_Kind);
   procedure Transfer_Tech (From, To : Player_Index; T : Tech_Kind);

   --  How P feels about Q, as a word.
   function Attitude_Word (P, Q : Player_Index) return String;
   function Attitude (P : Player_Index) return String;  --  towards human

end AI;
