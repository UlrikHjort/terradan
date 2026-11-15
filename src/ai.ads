-- ***************************************************************************
--                              Ada Empires - AI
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
