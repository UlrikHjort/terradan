-- ***************************************************************************
--                          Ada Empires - Civ_Types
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

package body Civ_Types is

   function To_Name (S : String) return Name_String is
      R : Name_String := (others => ' ');
      L : constant Natural := Natural'Min (S'Length, Name_Len);
   begin
      R (1 .. L) := S (S'First .. S'First + L - 1);
      return R;
   end To_Name;

   function Img (N : Name_String) return String is
      Last : Natural := Name_Len;
   begin
      while Last > 0 and then N (Last) = ' ' loop
         Last := Last - 1;
      end loop;
      return N (1 .. Last);
   end Img;

   function Img (N : Integer) return String is
      S : constant String := Integer'Image (N);
   begin
      if N < 0 then
         return S;
      else
         return S (S'First + 1 .. S'Last);
      end if;
   end Img;

end Civ_Types;
