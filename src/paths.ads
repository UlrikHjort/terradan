-- ***************************************************************************
--                            Ada Empires - Paths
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

--  Dijkstra flood fill over the map for a given unit.

with Civ_Types; use Civ_Types;

package Paths is

   Unreachable : constant Integer := Integer'Last / 2;

   type Cost_Map is array (0 .. Max_W - 1, 0 .. Max_H - 1) of Integer;
   Cost : Cost_Map;

   --  Flood from unit U.  Tiles occupied by foreign units/cities are only
   --  entered when they are the target (Tx, Ty).  If Known_Only, the
   --  unit's owner must have explored a tile to path through it.
   procedure Flood
     (U          : Unit_Id;
      Max_Cost   : Integer := 600;
      Tx, Ty     : Integer := -1;
      Known_Only : Boolean := False);

   --  After Flood: first step towards (Tx, Ty).  False if unreachable.
   function First_Step (Tx, Ty : Integer; Nx, Ny : out Integer)
     return Boolean;

   --  After Flood: the whole route from the start to (Tx, Ty).
   Max_Path : constant := 400;
   type Coord_Array is array (1 .. Max_Path) of Integer;
   procedure Trace (Tx, Ty : Integer; Xs, Ys : out Coord_Array;
                    N : out Natural);

end Paths;
