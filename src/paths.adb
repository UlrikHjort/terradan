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

with World; use World;

package body Paths is

   type Dir_Map is array (0 .. Max_W - 1, 0 .. Max_H - 1) of Natural;
   Prev_Dir : Dir_Map;     --  direction we came from (0 = start)
   Start_X, Start_Y : Integer := 0;

   type Heap_Entry is record
      C    : Integer;
      X, Y : Integer;
   end record;
   Heap_Max : constant := Max_W * Max_H * 8;
   Heap : array (1 .. Heap_Max) of Heap_Entry;
   Heap_N : Natural := 0;

   procedure Push (E : Heap_Entry) is
      I : Positive;
      Tmp : Heap_Entry;
   begin
      if Heap_N = Heap_Max then
         return;
      end if;
      Heap_N := Heap_N + 1;
      Heap (Heap_N) := E;
      I := Heap_N;
      while I > 1 and then Heap (I / 2).C > Heap (I).C loop
         Tmp := Heap (I / 2);
         Heap (I / 2) := Heap (I);
         Heap (I) := Tmp;
         I := I / 2;
      end loop;
   end Push;

   function Pop return Heap_Entry is
      Top : constant Heap_Entry := Heap (1);
      I   : Positive := 1;
      Tmp : Heap_Entry;
      C   : Positive;
   begin
      Heap (1) := Heap (Heap_N);
      Heap_N := Heap_N - 1;
      loop
         C := 2 * I;
         exit when C > Heap_N;
         if C + 1 <= Heap_N and then Heap (C + 1).C < Heap (C).C then
            C := C + 1;
         end if;
         exit when Heap (I).C <= Heap (C).C;
         Tmp := Heap (I);
         Heap (I) := Heap (C);
         Heap (C) := Tmp;
         I := C;
      end loop;
      return Top;
   end Pop;

   procedure Flood
     (U          : Unit_Id;
      Max_Cost   : Integer := 600;
      Tx, Ty     : Integer := -1;
      Known_Only : Boolean := False)
   is
      UR   : Unit_Rec renames G.Units (U);
      Full : constant Integer := Full_Moves (U);
      E    : Heap_Entry;
      TTx  : constant Integer := (if Tx >= 0 then Wrap_X (Tx) else -1);
   begin
      Cost := (others => (others => Unreachable));
      Prev_Dir := (others => (others => 0));
      Heap_N := 0;
      Start_X := UR.X;
      Start_Y := UR.Y;
      Cost (UR.X, UR.Y) := 0;
      Push ((0, UR.X, UR.Y));
      while Heap_N > 0 loop
         E := Pop;
         if E.C = Cost (E.X, E.Y) then
            exit when E.X = TTx and then E.Y = Ty;
            --  don't expand through occupied foreign tiles
            if (E.X = UR.X and then E.Y = UR.Y)
              or else (Tile_Owner (E.X, E.Y) = No_Player
                       or else Tile_Owner (E.X, E.Y) = UR.Owner)
            then
               for D in 1 .. 8 loop
                  declare
                     NX : constant Integer := Wrap_X (E.X + Dir_DX (D));
                     NY : constant Integer := E.Y + Dir_DY (D);
                     Ok : Boolean;
                     MC : Integer;
                     Own : Player_Id;
                  begin
                     if On_Map (NY) then
                        Ok := Terrain_Ok (U, NX, NY);
                        if Ok and then Known_Only
                          and then not Explored (UR.Owner, NX, NY)
                        then
                           Ok := False;
                        end if;
                        if Ok then
                           Own := Tile_Owner (NX, NY);
                           if Own /= No_Player and then Own /= UR.Owner
                             and then not (NX = TTx and then NY = Ty)
                           then
                              Ok := False;
                           end if;
                        end if;
                        if Ok then
                           MC := Integer'Min
                             (Move_Cost (U, E.X, E.Y, NX, NY), Full);
                           if E.C + MC < Cost (NX, NY)
                             and then E.C + MC <= Max_Cost
                           then
                              Cost (NX, NY) := E.C + MC;
                              Prev_Dir (NX, NY) := D;
                              Push ((E.C + MC, NX, NY));
                           end if;
                        end if;
                     end if;
                  end;
               end loop;
            end if;
         end if;
      end loop;
   end Flood;

   function First_Step (Tx, Ty : Integer; Nx, Ny : out Integer)
     return Boolean
   is
      CX : Integer := Wrap_X (Tx);
      CY : Integer := Ty;
      PX, PY : Integer;
      D  : Natural;
      Guard : Natural := 0;
   begin
      Nx := CX;
      Ny := CY;
      if not On_Map (Ty) or else Cost (CX, CY) >= Unreachable then
         return False;
      end if;
      if CX = Start_X and then CY = Start_Y then
         return False;
      end if;
      loop
         D := Prev_Dir (CX, CY);
         exit when D = 0;
         PX := Wrap_X (CX - Dir_DX (D));
         PY := CY - Dir_DY (D);
         if PX = Start_X and then PY = Start_Y then
            Nx := CX;
            Ny := CY;
            return True;
         end if;
         CX := PX;
         CY := PY;
         Guard := Guard + 1;
         exit when Guard > Map_W * Map_H;
      end loop;
      return False;
   end First_Step;

   procedure Trace (Tx, Ty : Integer; Xs, Ys : out Coord_Array;
                    N : out Natural)
   is
      CX : Integer := Wrap_X (Tx);
      CY : Integer := Ty;
      D  : Natural;
      Rev_X, Rev_Y : Coord_Array := (others => 0);
   begin
      Xs := (others => 0);
      Ys := (others => 0);
      N := 0;
      if not On_Map (Ty) or else Cost (CX, CY) >= Unreachable then
         return;
      end if;
      while N < Max_Path loop
         N := N + 1;
         Rev_X (N) := CX;
         Rev_Y (N) := CY;
         D := Prev_Dir (CX, CY);
         exit when D = 0;
         CX := Wrap_X (CX - Dir_DX (D));
         CY := CY - Dir_DY (D);
      end loop;
      for I in 1 .. N loop
         Xs (I) := Rev_X (N - I + 1);
         Ys (I) := Rev_Y (N - I + 1);
      end loop;
   end Trace;

end Paths;
