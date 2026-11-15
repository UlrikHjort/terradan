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

with Rules; use Rules;
with World; use World;
with Logic; use Logic;
with AI;

package body Advisors is

   function Title (T : Topic) return String is
   begin
      case T is
         when Domestic    => return "Domestic Advisor";
         when Military    => return "Military Advisor";
         when Science     => return "Science Advisor";
         when Foreign     => return "Foreign Advisor";
         when Environment => return "Environmental Advisor";
      end case;
   end Title;

   function Plural (N : Natural; One, Many : String) return String is
     (Img (N) & " " & (if N = 1 then One else Many));

   function Defenders (C : City_Id) return Natural is
      N   : Natural := 0;
      Cur : Unit_Id := G.Map (G.Cities (C).X, G.Cities (C).Y).Units;
   begin
      while Cur /= No_Unit loop
         if Is_Military (Cur) and then not Is_Ship (Cur)
           and then not Is_Air (Cur)
         then
            N := N + 1;
         end if;
         Cur := G.Units (Cur).Next;
      end loop;
      return N;
   end Defenders;

   --  Visible enemy military units within R tiles of (X, Y).
   function Threat (P : Player_Index; X, Y, R : Integer) return Natural is
      N : Natural := 0;
   begin
      for DY in -R .. R loop
         for DX in -R .. R loop
            declare
               TX : constant Integer := Wrap_X (X + DX);
               TY : constant Integer := Y + DY;
               Cur : Unit_Id;
            begin
               if On_Map (TY) and then Visible (P, TX, TY) then
                  Cur := G.Map (TX, TY).Units;
                  while Cur /= No_Unit loop
                     if Is_Military (Cur)
                       and then At_War (P, G.Units (Cur).Owner)
                     then
                        N := N + 1;
                     end if;
                     Cur := G.Units (Cur).Next;
                  end loop;
               end if;
            end;
         end loop;
      end loop;
      return N;
   end Threat;

   function Council (P : Player_Index) return Advice_Vectors.Vector is
      PR   : Player_Rec renames G.Players (P);
      All_A : Advice_Vectors.Vector;
      Result : Advice_Vectors.Vector;

      procedure Say (T : Topic; Text : String; Urgent : Boolean := False) is
      begin
         All_A.Append ((About => T, Text => To_Unbounded_String (Text),
                        Urgent => Urgent));
      end Say;

      procedure Domestic_Advice is
         Starving, Capped, Celebrating : Natural := 0;
         Income : constant Integer := Gold_Income (P);
      begin
         for C in City_Index loop
            if G.Cities (C).Alive and then G.Cities (C).Owner = P then
               declare
                  CR : City_Rec renames G.Cities (C);
                  S  : constant City_Stats := Compute (C);
               begin
                  if S.Disorder then
                     Say (Domestic, City_Name (C) & " is in civil disorder."
                          & " Raise the luxury rate, make entertainers or"
                          & " build a Temple.", True);
                  elsif S.Unhappy > S.Happy and then S.Unhappy >= 2 then
                     Say (Domestic, City_Name (C) & " is close to riots ("
                          & Plural (S.Unhappy, "unhappy citizen",
                                    "unhappy citizens") & ").");
                  end if;
                  if S.Food_Surplus < 0 then
                     Starving := Starving + 1;
                     Say (Domestic, City_Name (C) & " is starving ("
                          & Img (S.Food_Surplus) & " food a turn).",
                          CR.Food + 2 * S.Food_Surplus < 0);
                  end if;
                  if CR.Size >= Max_Size (C) then
                     Capped := Capped + 1;
                     if Can_Build (C, Aqueduct) then
                        Say (Domestic, City_Name (C)
                             & " cannot grow without an Aqueduct.");
                     end if;
                  end if;
                  if CR.Celebrating then
                     Celebrating := Celebrating + 1;
                  end if;
               end;
            end if;
         end loop;
         if Income < 0 then
            Say (Domestic, "The treasury loses " & Img (-Income)
                 & " gold a turn. Raise taxes or cut building upkeep.",
                 PR.Gold + 5 * Income < 0);
         end if;
         if PR.Anarchy_Turns = 0 then
            for Gv in reverse Government_Kind range Monarchy .. Democracy loop
               if Gv > PR.Gov and then Can_Use_Gov (P, Gv) then
                  Say (Domestic, "We know how to rule as a "
                       & Img (Gov_Table (Gv).Name) & "; it would serve us"
                       & " better than " & Img (Gov_Table (PR.Gov).Name)
                       & (if Gv >= Republic then
                            " (more trade, but war makes people unhappy)."
                          else "."));
                  exit;
               end if;
            end loop;
         end if;
         if Celebrating > 0 then
            Say (Domestic, Plural (Celebrating, "city celebrates",
                                   "cities celebrate")
                 & " We Love the King Day.");
         end if;
         if City_Count (P) = 0 then
            Say (Domestic, "We have no cities! Found one with Settlers (B).",
                 True);
         end if;
      end Domestic_Advice;

      procedure Military_Advice is
         Old_Units, Low_Fuel : Natural := 0;
         Our : constant Natural := Strength (P);
      begin
         for C in City_Index loop
            if G.Cities (C).Alive and then G.Cities (C).Owner = P then
               declare
                  CR : City_Rec renames G.Cities (C);
                  N  : constant Natural := Threat (P, CR.X, CR.Y, 3);
               begin
                  if Defenders (C) = 0 then
                     Say (Military, City_Name (C) & " has no defenders!",
                          True);
                  end if;
                  if N > 0 then
                     Say (Military, Plural (N, "enemy unit", "enemy units")
                          & " near " & City_Name (C) & "."
                          & (if not Has_Building (C, City_Walls)
                               and then Can_Build (C, City_Walls)
                             then " City Walls would triple its defence."
                             else ""), True);
                  end if;
                  if G.Wonders (Manhattan_Project) /= No_City
                    and then CR.Size >= 8
                    and then not CR.Buildings (SDI_Defense)
                    and then Can_Build (C, SDI_Defense)
                  then
                     Say (Military, "The Manhattan Project exists: "
                          & City_Name (C) & " needs an SDI Defense against"
                          & " nuclear attack.");
                  end if;
               end;
            end if;
         end loop;
         for U in Unit_Index loop
            if G.Units (U).Alive and then G.Units (U).Owner = P then
               if Upgrade_Target (P, G.Units (U).Kind) /= G.Units (U).Kind
               then
                  Old_Units := Old_Units + 1;
               end if;
               if Is_Air (U) and then not At_Base (U)
                 and then Unit_Table (G.Units (U).Kind).Fuel
                   - G.Units (U).Fuel_Used <= 1
               then
                  Low_Fuel := Low_Fuel + 1;
               end if;
            end if;
         end loop;
         if Low_Fuel > 0 then
            Say (Military, Plural (Low_Fuel, "aircraft", "aircraft")
                 & " must land in a city or on a carrier this turn.", True);
         end if;
         if Old_Units > 0 then
            Say (Military, Plural (Old_Units, "unit is", "units are")
                 & " obsolete; upgrade them in a city with Shift+U.");
         end if;
         for Q in 1 .. Last_Civ_Player loop
            if Q /= P and then Is_Alive (Q)
              and then PR.Relations (Q) /= No_Contact
            then
               declare
                  Their : constant Natural := Strength (Q);
               begin
                  if Their > 2 * Our + 10 then
                     Say (Military, "The " & Civ_Name (Q) & " army is far"
                          & " stronger than ours.", At_War (P, Q));
                  elsif At_War (P, Q) and then Our > 2 * Their + 10 then
                     Say (Military, "We are much stronger than the "
                          & Civ_Name (Q) & ". Their cities are ripe for"
                          & " the taking.");
                  end if;
               end;
            end if;
         end loop;
      end Military_Advice;

      procedure Science_Advice is
         Income : constant Integer := Research_Income (P);
         No_Lib : Natural := 0;
      begin
         if PR.Researching = No_Tech then
            if Any_Research (P) then
               Say (Science, "We are not researching anything. Choose a"
                    & " goal in the Science Advisor.", True);
            end if;
         else
            Say (Science, "Researching "
                 & Img (Tech_Table (PR.Researching).Name)
                 & (if Income > 0 then
                      ": about " & Plural (Integer'Max
                        (1, (Tech_Cost (P) - PR.Bulbs + Income - 1) / Income),
                        "turn.", "turns.")
                    else ": no progress at all!"),
                 Income <= 0);
         end if;
         for C in City_Index loop
            if G.Cities (C).Alive and then G.Cities (C).Owner = P
              and then Can_Build (C, Library)
              and then Compute (C).Trade >= 6
            then
               No_Lib := No_Lib + 1;
            end if;
         end loop;
         if No_Lib > 0 then
            Say (Science, Plural (No_Lib, "city has", "cities have")
                 & " plenty of trade but no Library.");
         end if;
         if PR.Tax >= 7 and then PR.Gold > 300 then
            Say (Science, "The treasury is full; a higher science rate"
                 & " would speed up research.");
         end if;
         if not Has_Tech (P, Space_Flight) then
            for Q in 1 .. Last_Civ_Player loop
               if Q /= P and then Is_Alive (Q)
                 and then Has_Tech (Q, Space_Flight)
                 and then PR.Relations (Q) /= No_Contact
               then
                  Say (Science, "The " & Civ_Name (Q) & " have mastered"
                       & " Space Flight before us.", True);
               end if;
            end loop;
         end if;
      end Science_Advice;

      procedure Foreign_Advice is
      begin
         for Q in 1 .. Last_Civ_Player loop
            if Q /= P and then Is_Alive (Q)
              and then PR.Relations (Q) /= No_Contact
            then
               declare
                  Mood : constant String := AI.Attitude_Word (P => Q, Q => P);
                  A    : constant Integer := G.Players (Q).Attitude (P);
               begin
                  case PR.Relations (Q) is
                     when War =>
                        Say (Foreign, "We are at war with the "
                             & Civ_Name (Q) & " (they are " & Mood & ").");
                     when Ceasefire =>
                        Say (Foreign, "Our ceasefire with the "
                             & Civ_Name (Q) & " ends in "
                             & Plural (Integer'Max
                                 (0, 16 - PR.Relation_Age (Q)), "turn",
                                 "turns")
                             & ". Make peace before it runs out.",
                             PR.Relation_Age (Q) >= 12);
                     when others =>
                        if A <= -30 then
                           Say (Foreign, "The " & Civ_Name (Q) & " are "
                                & Mood & " and may declare war on us.",
                                True);
                        else
                           Say (Foreign, "The " & Civ_Name (Q) & " are "
                                & Mood & ".");
                        end if;
                  end case;
                  if not PR.Embassy (Q) and then Has_Tech (P, Writing) then
                     Say (Foreign, "We have no embassy with the "
                          & Civ_Name (Q) & "; a Diplomat could set one up.");
                  end if;
               end;
            end if;
         end loop;
         --  the space race
         for C in City_Index loop
            declare
               CR : City_Rec renames G.Cities (C);
            begin
               if CR.Alive and then CR.Owner /= P
                 and then not CR.Prod.Is_Unit
                 and then CR.Prod.Building = Space_Colony
                 and then PR.Relations (CR.Owner) /= No_Contact
               then
                  Say (Foreign, "The " & Civ_Name (CR.Owner)
                       & " are building the Space Colony"
                       & (if PR.Embassy (CR.Owner) then
                            " in " & City_Name (C) & " ("
                            & Img (CR.Shields * 100
                                   / Building_Table (Space_Colony).Cost)
                            & "% done)"
                          else "")
                       & "! Stop them or win first.", True);
               end if;
            end;
         end loop;
         if All_A.Is_Empty
           or else All_A.Last_Element.About /= Foreign
         then
            Say (Foreign, "We have not met any other civilization yet.");
         end if;
      end Foreign_Advice;

      procedure Environment_Advice is
         Ours : Natural := 0;
         Trend : constant Integer := Warming_Trend;
      begin
         for C in City_Index loop
            if G.Cities (C).Alive and then G.Cities (C).Owner = P then
               for I in 2 .. Num_Radius loop
                  if On_Map (City_Tile_Y (C, I))
                    and then G.Map (City_Tile_X (C, I), City_Tile_Y (C, I))
                               .Pollution
                  then
                     Ours := Ours + 1;
                  end if;
               end loop;
               declare
                  Risk : constant Natural := Pollution_Chance (C);
               begin
                  if Risk >= 10 then
                     Say (Environment, City_Name (C) & " pollutes ("
                          & Img (Risk) & "% a turn)."
                          & (if Can_Build (C, Mass_Transit)
                               then " Build Mass Transit."
                             elsif Can_Build (C, Recycling_Center)
                               then " Build a Recycling Center."
                             else ""));
                  end if;
               end;
            end if;
         end loop;
         if Ours > 0 then
            Say (Environment, Plural (Ours, "polluted tile", "polluted tiles")
                 & " around our cities. Send Settlers to clean up (P).",
                 Ours >= 4);
         end if;
         if G.Warming > 0 or else Trend > 0 then
            Say (Environment, "The global warming meter stands at "
                 & Img (G.Warming) & "%"
                 & (if Trend > 0 then " and is rising."
                    elsif Trend < 0 then " and is falling." else ".")
                 & " At 100% the climate changes.", G.Warming >= 60);
         end if;
      end Environment_Advice;
   begin
      Domestic_Advice;
      Military_Advice;
      Science_Advice;
      Foreign_Advice;
      Environment_Advice;
      for T in Topic loop
         for Urgent_First in reverse Boolean loop
            for A of All_A loop
               if A.About = T and then A.Urgent = Urgent_First then
                  Result.Append (A);
               end if;
            end loop;
         end loop;
      end loop;
      return Result;
   end Council;

   function Most_Urgent (P : Player_Index) return String is
   begin
      for A of Council (P) loop
         if A.Urgent then
            return To_String (A.Text);
         end if;
      end loop;
      return "";
   end Most_Urgent;

end Advisors;
