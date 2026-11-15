-- ***************************************************************************
--                           Ada Empires - Advisors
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
