-- ***************************************************************************
--                          Ada Empires - Game_Flow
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

with Ada.Streams.Stream_IO;
with Ada.Directories;
with Ada.Exceptions;
with Ada.Text_IO;
with Ada.Environment_Variables;
with Civ_Types; use Civ_Types;
with World; use World;
with Logic;
with AI;
with Barbarians;

package body Game_Flow is

   Magic : constant Integer := 16#71F0_0006#;

   function Save_Dir return String is
      use Ada.Environment_Variables;
      Base : constant String :=
        (if Exists ("XDG_DATA_HOME") and then Value ("XDG_DATA_HOME") /= ""
         then Value ("XDG_DATA_HOME")
         elsif Exists ("HOME") then Value ("HOME") & "/.local/share"
         else ".");
      Dir  : constant String := Base & "/ada-civ/saves";
   begin
      if not Ada.Directories.Exists (Dir) then
         Ada.Directories.Create_Path (Dir);
      end if;
      return Dir;
   exception
      when others =>
         return ".";
   end Save_Dir;

   function Autosave_Path return String is
   begin
      return Save_Dir & "/autosave.sav";
   end Autosave_Path;

   function Quicksave_Path return String is
   begin
      return Save_Dir & "/quicksave.sav";
   end Quicksave_Path;

   function Status return Outcome is
      Others_Alive : Boolean := False;
   begin
      if G.Space_Winner = Human then
         return Space_Victory;
      elsif G.Space_Winner /= No_Player then
         return Space_Defeat;
      end if;
      if not G.Players (Human).Alive then
         return Defeat;
      end if;
      for P in 2 .. G.Num_Players loop
         if G.Players (P).Alive then
            Others_Alive := True;
         end if;
      end loop;
      if not Others_Alive then
         return Victory;
      end if;
      if G.Turn >= Last_Turn then
         return Time_Up;
      end if;
      return Playing;
   end Status;

   procedure Record_History is
   begin
      if G.Turn >= History_Turns then
         return;
      end if;
      for P in Player_Index loop
         if G.Players (P).Alive then
            G.History (G.Turn, P, Score_M)    := Logic.Score (P);
            G.History (G.Turn, P, Techs_M)    := Known_Count (P);
            G.History (G.Turn, P, Military_M) := Logic.Strength (P);
            G.History (G.Turn, P, Cities_M)   := City_Count (P);
         end if;
      end loop;
   end Record_History;

   --  An unexpected error in one computer player's turn must not leave
   --  the game turn half finished: log it and carry on with the others.
   procedure Report (Who : String; E : Ada.Exceptions.Exception_Occurrence)
   is
   begin
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "Ada Empires: error in " & Who
         & "'s turn: " & Ada.Exceptions.Exception_Information (E));
      Message (Human, "Internal error during the " & Who & " turn ("
               & Ada.Exceptions.Exception_Name (E) & ").");
   end Report;

   procedure End_Human_Turn is
   begin
      Record_History;
      if G.Game_Over then
         return;
      end if;
      for P in 2 .. G.Num_Players loop
         if G.Players (P).Alive then
            begin
               Logic.Begin_Turn (P);
               if G.Space_Winner = No_Player then
                  AI.Play_Turn (P);
               end if;
            exception
               when E : others =>
                  Report (Civ_Name (P), E);
            end;
            if G.Space_Winner /= No_Player then
               G.Game_Over := True;
               return;
            end if;
         end if;
      end loop;
      if G.Barbarians and then G.Players (Barbarian).Alive then
         begin
            Logic.Begin_Turn (Barbarian);
            Barbarians.Play_Turn;
         exception
            when E : others =>
               Report ("Barbarians", E);
         end;
      end if;
      for P in 1 .. G.Num_Players loop
         Logic.Check_Player (P);
      end loop;
      Logic.End_Round;
      G.Turn := G.Turn + 1;
      if Status /= Playing then
         G.Game_Over := True;
         return;
      end if;
      Logic.Begin_Turn (Human);
      if G.Space_Winner /= No_Player then
         G.Game_Over := True;
         return;
      end if;
      Logic.Run_Orders (Human);
      Update_Visibility (Human);
      if Autosave_Enabled and then G.Turn mod Autosave_Every = 0 then
         declare
            Ok : constant Boolean := Save_Game (Autosave_Path);
            pragma Unreferenced (Ok);
         begin
            null;
         end;
      end if;
   end End_Human_Turn;

   function Save_Game (Path : String) return Boolean is
      use Ada.Streams.Stream_IO;
      F : File_Type;
   begin
      Create (F, Out_File, Path);
      Integer'Write (Stream (F), Magic);
      Game_State'Write (Stream (F), G);
      Close (F);
      return True;
   exception
      when others =>
         if Is_Open (F) then
            Close (F);
         end if;
         return False;
   end Save_Game;

   type State_Access is access Game_State;
   Temp : State_Access := null;

   function Load_Game (Path : String) return Boolean is
      use Ada.Streams.Stream_IO;
      F : File_Type;
      M : Integer;
   begin
      if Temp = null then
         Temp := new Game_State;
      end if;
      Open (F, In_File, Path);
      Integer'Read (Stream (F), M);
      if M /= Magic then
         Close (F);
         return False;
      end if;
      Game_State'Read (Stream (F), Temp.all);
      Close (F);
      G := Temp.all;
      Map_W := G.Width;
      Map_H := G.Height;
      Clear_Messages;
      Message (Human, "Game loaded.");
      return True;
   exception
      when others =>
         if Is_Open (F) then
            Close (F);
         end if;
         return False;
   end Load_Game;

end Game_Flow;
