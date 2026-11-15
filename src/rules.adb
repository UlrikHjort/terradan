-- ***************************************************************************
--                            Ada Empires - Rules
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

package body Rules is

   function "+" (A, B : Yield) return Yield is
   begin
      return (A.Food + B.Food, A.Shields + B.Shields, A.Trade + B.Trade);
   end "+";

   function N (S : String) return Name_String renames To_Name;

   Civ_Table : constant Civ_Table_Type :=
     (1 => (N ("Romans"), N ("Roman"),
            (N ("Rome"), N ("Caesarea"), N ("Carthage"), N ("Nicopolis"),
             N ("Byzantium"), N ("Brundisium"), N ("Syracuse"), N ("Antioch"),
             N ("Palmyra"), N ("Cyrene"), N ("Gordion"), N ("Tyrus"),
             N ("Ravenna"), N ("Seleucia"), N ("Artaxata"), N ("Capua"))),
      2 => (N ("Babylonians"), N ("Babylonian"),
            (N ("Babylon"), N ("Ur"), N ("Nineveh"), N ("Ashur"),
             N ("Ellipi"), N ("Akkad"), N ("Eridu"), N ("Kish"),
             N ("Nippur"), N ("Shuruppak"), N ("Zariqum"), N ("Izibia"),
             N ("Nimrud"), N ("Arbela"), N ("Zamua"), N ("Lagash"))),
      3 => (N ("Germans"), N ("German"),
            (N ("Berlin"), N ("Leipzig"), N ("Hamburg"), N ("Bremen"),
             N ("Frankfurt"), N ("Bonn"), N ("Nuremberg"), N ("Cologne"),
             N ("Hannover"), N ("Munich"), N ("Stuttgart"), N ("Heidelberg"),
             N ("Salzburg"), N ("Konigsberg"), N ("Dortmund"),
             N ("Brandenburg"))),
      4 => (N ("Egyptians"), N ("Egyptian"),
            (N ("Thebes"), N ("Memphis"), N ("Oryx"), N ("Heliopolis"),
             N ("Gaza"), N ("Alexandria"), N ("Byblos"), N ("Cairo"),
             N ("Coptos"), N ("Edfu"), N ("Pithom"), N ("Busiris"),
             N ("Athribis"), N ("Mendes"), N ("Tanis"), N ("Abydos"))),
      5 => (N ("Greeks"), N ("Greek"),
            (N ("Athens"), N ("Sparta"), N ("Corinth"), N ("Delphi"),
             N ("Eretria"), N ("Pharsalos"), N ("Argos"), N ("Mycenae"),
             N ("Herakleia"), N ("Olympia"), N ("Ephesos"), N ("Rhodes"),
             N ("Knossos"), N ("Troy"), N ("Pergamon"), N ("Miletos"))),
      6 => (N ("Chinese"), N ("Chinese"),
            (N ("Beijing"), N ("Shanghai"), N ("Canton"), N ("Nanjing"),
             N ("Tsingtao"), N ("Hangchow"), N ("Tientsin"), N ("Tatung"),
             N ("Macao"), N ("Anyang"), N ("Shantung"), N ("Chinan"),
             N ("Kaifeng"), N ("Ningpo"), N ("Paoting"), N ("Yangchow"))),
      7 => (N ("Aztecs"), N ("Aztec"),
            (N ("Tenochtitlan"), N ("Chiauhtla"), N ("Chapultepec"),
             N ("Coatepec"), N ("Ayotzinco"), N ("Itzapalapa"),
             N ("Iztapam"), N ("Mixcoac"), N ("Tacubaya"), N ("Tecamac"),
             N ("Tepezinco"), N ("Ticoman"), N ("Tlaxcala"), N ("Xaltocan"),
             N ("Xicalango"), N ("Zumpanco"))),
      8 => (N ("Zulus"), N ("Zulu"),
            (N ("Ulundi"), N ("Zimbabwe"), N ("Bapedi"), N ("Hlobane"),
             N ("Isandhlwana"), N ("Intombe"), N ("Mpondo"), N ("Ngome"),
             N ("Swazi"), N ("Tugela"), N ("Umtata"), N ("Umfolozi"),
             N ("Ibabanago"), N ("Isipezi"), N ("Amatikulu"),
             N ("Zunquin"))),
      9 => (N ("Russians"), N ("Russian"),
            (N ("Moscow"), N ("Novgorod"), N ("Kiev"), N ("Minsk"),
             N ("Smolensk"), N ("Odessa"), N ("Sevastopol"), N ("Tiflis"),
             N ("Yekaterinburg"), N ("Yakutsk"), N ("Vladivostok"),
             N ("Vladimir"), N ("Krasnoyarsk"), N ("Riga"), N ("Rostov"),
             N ("Astrakhan"))),
      10 => (N ("Mongols"), N ("Mongol"),
             (N ("Karakorum"), N ("Samarkand"), N ("Bokhara"),
              N ("Nishapur"), N ("Kashgar"), N ("Tabriz"), N ("Aleppo"),
              N ("Kabul"), N ("Ormuz"), N ("Basra"), N ("Khanbalyk"),
              N ("Khorasan"), N ("Shangtu"), N ("Kazan"), N ("Otrar"),
              N ("Herat"))),
      11 => (N ("Barbarians"), N ("Barbarian"),
             (N ("Hordeburg"), N ("Raider Camp"), N ("Skullhold"),
              N ("Ashfort"), N ("Wolfden"), N ("Blackrock"), N ("Ironhut"),
              N ("Bonepile"), N ("Redtent"), N ("Grimwatch"), N ("Fangmoor"),
              N ("Ravenmark"), N ("Smokehill"), N ("Thornwall"),
              N ("Dustcamp"), N ("Stormhold"))));

   function Civ (I : Any_Civ_Index) return Civ_Info is
   begin
      return Civ_Table (I);
   end Civ;

   function Work_Turns (T : Terrain_Kind; O : Order_Kind) return Natural is
      Info : Terrain_Info renames Terrain_Table (T);
   begin
      case O is
         when Build_Road       => return Info.Road_Turns;
         when Build_Railroad   => return Info.Road_Turns + 3;
         when Build_Irrigation => return Info.Irr_Turns;
         when Build_Mine       => return Info.Mine_Turns;
         when Clean_Up         => return 3;
         when others           => return 0;
      end case;
   end Work_Turns;

end Rules;
