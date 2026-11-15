-- ***************************************************************************
--                            Ada Empires - Sound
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

with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Ada.Numerics.Float_Random;
with Ada.Streams.Stream_IO;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Interfaces; use Interfaces;
with GNAT.OS_Lib;

package body Sound is

   Rate   : constant := 22_050;
   Dir    : Unbounded_String;
   Player : Unbounded_String;
   Ready  : Boolean := False;
   Noise  : Ada.Numerics.Float_Random.Generator;

   type Sample_Array is array (Natural range <>) of Float;

   function File_Of (E : Effect) return String is
   begin
      return To_String (Dir) & "/" & Effect'Image (E) & ".wav";
   end File_Of;

   procedure Write_Wav (Path : String; S : Sample_Array) is
      use Ada.Streams.Stream_IO;
      F : File_Type;
      Bytes : constant Unsigned_32 := Unsigned_32 (S'Length) * 2;

      procedure W32 (V : Unsigned_32) is
      begin
         Unsigned_32'Write (Stream (F), V);
      end W32;
      procedure W16 (V : Unsigned_16) is
      begin
         Unsigned_16'Write (Stream (F), V);
      end W16;
      procedure Tag (T : String) is
      begin
         String'Write (Stream (F), T);
      end Tag;
   begin
      Create (F, Out_File, Path);
      Tag ("RIFF");
      W32 (36 + Bytes);
      Tag ("WAVE");
      Tag ("fmt ");
      W32 (16);
      W16 (1);                 --  PCM
      W16 (1);                 --  mono
      W32 (Rate);
      W32 (Rate * 2);
      W16 (2);
      W16 (16);
      Tag ("data");
      W32 (Bytes);
      for X of S loop
         declare
            V : constant Float := Float'Max (-1.0, Float'Min (1.0, X));
         begin
            Integer_16'Write (Stream (F), Integer_16 (V * 30_000.0));
         end;
      end loop;
      Close (F);
   end Write_Wav;

   --  A note: frequency, start and length in seconds, a little harmonic
   --  content and an exponential decay.
   procedure Note (S : in out Sample_Array; Freq, Start, Len : Float;
                   Vol : Float := 0.5; Bright : Float := 0.3)
   is
      First : constant Natural := Natural (Start * Float (Rate));
      Count : constant Natural := Natural (Len * Float (Rate));
      Two_Pi : constant Float := 2.0 * Ada.Numerics.Pi;
   begin
      for I in 0 .. Count - 1 loop
         exit when First + I > S'Last;
         declare
            T   : constant Float := Float (I) / Float (Rate);
            Env : constant Float :=
              Float'Min (1.0, T * 200.0) * Exp (-3.5 * T / Len);
            V   : constant Float :=
              Sin (Two_Pi * Freq * T)
              + Bright * Sin (Two_Pi * 2.0 * Freq * T)
              + Bright * 0.5 * Sin (Two_Pi * 3.0 * Freq * T);
         begin
            S (First + I) := S (First + I) + Vol * Env * V / (1.0 + Bright);
         end;
      end loop;
   end Note;

   procedure Drum (S : in out Sample_Array; Start, Len : Float;
                   Vol : Float := 0.6)
   is
      First : constant Natural := Natural (Start * Float (Rate));
      Count : constant Natural := Natural (Len * Float (Rate));
      Prev  : Float := 0.0;
   begin
      for I in 0 .. Count - 1 loop
         exit when First + I > S'Last;
         declare
            T   : constant Float := Float (I) / Float (Rate);
            Env : constant Float := Exp (-8.0 * T / Len);
            N   : constant Float :=
              2.0 * Ada.Numerics.Float_Random.Random (Noise) - 1.0;
            V   : constant Float := 0.7 * Prev + 0.3 * N;  --  low-pass
         begin
            Prev := V;
            S (First + I) := S (First + I)
              + Vol * Env * (V * 2.0 + 0.6 * Sin (2.0 * Ada.Numerics.Pi
                                                   * 70.0 * T));
         end;
      end loop;
   end Drum;

   function Hz (Semitones_From_A4 : Integer) return Float is
   begin
      return 440.0 * 2.0 ** (Float (Semitones_From_A4) / 12.0);
   end Hz;

   procedure Make (E : Effect) is
      S : Sample_Array (0 .. Rate * 2) := (others => 0.0);
      Last : Float := 0.5;
   begin
      case E is
         when Victory_Fx =>
            Drum (S, 0.0, 0.15, 0.5);
            Note (S, Hz (3), 0.05, 0.12);
            Note (S, Hz (7), 0.15, 0.12);
            Note (S, Hz (10), 0.25, 0.35);
            Last := 0.65;
         when Defeat_Fx =>
            Drum (S, 0.0, 0.3, 0.6);
            Note (S, Hz (-2), 0.05, 0.2, 0.45, 0.6);
            Note (S, Hz (-6), 0.25, 0.2, 0.45, 0.6);
            Note (S, Hz (-11), 0.45, 0.5, 0.45, 0.6);
            Last := 1.0;
         when City_Fx =>
            Note (S, Hz (7), 0.0, 0.5, 0.4, 0.1);
            Note (S, Hz (12), 0.18, 0.7, 0.4, 0.1);
            Last := 0.95;
         when Tech_Fx =>
            for I in 0 .. 3 loop
               Note (S, Hz (3 + 4 * I - (if I = 3 then 1 else 0)),
                     Float (I) * 0.09, 0.4, 0.35, 0.05);
            end loop;
            Last := 0.75;
         when Wonder_Fx =>
            Note (S, Hz (-9), 0.0, 1.2, 0.3, 0.4);
            Note (S, Hz (-5), 0.0, 1.2, 0.3, 0.4);
            Note (S, Hz (-2), 0.0, 1.2, 0.3, 0.4);
            Note (S, Hz (3), 0.25, 1.0, 0.35, 0.4);
            Last := 1.4;
         when Capture_Fx =>
            Drum (S, 0.0, 0.12);
            Drum (S, 0.14, 0.12);
            Note (S, Hz (-2), 0.28, 0.15, 0.4, 0.6);
            Note (S, Hz (5), 0.42, 0.45, 0.4, 0.6);
            Last := 0.95;
         when War_Fx =>
            for I in 0 .. 5 loop
               Drum (S, Float (I) * 0.11, 0.2, 0.4 + Float (I) * 0.05);
            end loop;
            Note (S, Hz (-14), 0.6, 0.6, 0.5, 0.8);
            Last := 1.3;
      end case;
      Write_Wav (File_Of (E),
                 S (0 .. Natural'Min (S'Last, Natural (Last * Float (Rate)))));
   end Make;

   procedure Init is
      use GNAT.OS_Lib;
      Base : constant String :=
        (if Ada.Environment_Variables.Exists ("XDG_RUNTIME_DIR")
         then Ada.Environment_Variables.Value ("XDG_RUNTIME_DIR")
         else "/tmp");

      procedure Try (Name : String) is
         P : GNAT.OS_Lib.String_Access;
      begin
         if Length (Player) > 0 then
            return;
         end if;
         P := Locate_Exec_On_Path (Name);
         if P /= null then
            Player := To_Unbounded_String (P.all);
            Free (P);
         end if;
      end Try;
   begin
      Try ("paplay");
      Try ("pw-play");
      Try ("aplay");
      if Length (Player) = 0 then
         return;
      end if;
      Dir := To_Unbounded_String (Base & "/ada-civ-sounds");
      Ada.Directories.Create_Path (To_String (Dir));
      Ada.Numerics.Float_Random.Reset (Noise, 4242);
      for E in Effect loop
         Make (E);
      end loop;
      Ready := True;
   exception
      when others =>
         Ready := False;
   end Init;

   function Available return Boolean is
   begin
      return Ready;
   end Available;

   procedure Play (E : Effect) is
      use GNAT.OS_Lib;
      Args : Argument_List_Access;
      Ok   : Boolean;
      pragma Warnings (Off, Ok);
   begin
      if not Ready or else not Enabled then
         return;
      end if;
      --  the shell backgrounds the player and exits at once
      Args := Argument_String_To_List
        ("-c """ & To_String (Player) & " " & File_Of (E)
         & " >/dev/null 2>&1 &""");
      Spawn ("/bin/sh", Args.all, Ok);
      Free (Args);
   exception
      when others =>
         null;
   end Play;

end Sound;
