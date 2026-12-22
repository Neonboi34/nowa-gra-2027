# Nadwozia z Blendera

[Porównanie prowadzenia pierwszych 39 samochodów](prowadzenie.md) · [Brzdąc z przodu i z tyłu](brzdac.png)

## Rozpoznawanie aut z góry

[Stolica GT i Morawa RS przed zmianą](gt-rs-before.png) · [Po zmianie](gt-rs.png)

Po lewej jest Stolica GT z długą maską, dwoma zestawami szczelin nad błotnikami i dzieloną tylną szybą. Po prawej stoi Morawa RS z długim czarnym dachem, trójkątnymi okienkami za tylnymi drzwiami i niską lotką. Każdy model ma osobną funkcję budującą nadwozie w Blenderze.

Wszystkie 53 lokalne modele mają nadwozia z Blendera. Na planszach porównawczych `shapes`, `local` i `base` pojazdy mają ten sam lakier bazowy. W każdym rzędzie nazwy podano od lewej do prawej. Oznaczenia odpowiadają identyfikatorom w grze.

### [39 aut z Blendera](shapes.png) · [Poprzedni wygląd](shapes-before.png)

| Rząd | Identyfikatory |
| --- | --- |
| 1 | bis, piatka, szostka, tik, lipa, zajac, beskid, plus, mis, kant |
| 2 | kant_k, jamnik, borewicz, mazur, stratos, mazur_s, mazur_k, bursztyn, fala, fala_s |
| 3 | kropka, szosa, perla, smuga, bawaria, morawa_rs, luk, grot, zar_am, stolica_gt |
| 4 | klin, szlak, szlak_x, polo, szlak_s, sport, brzdac, zuk_a, zar |

W modelach Miś, Kant Kombi, Mazur Kombi i Bursztyn F wyposażenie na dachu jest częścią siatki. Widać je w każdym egzemplarzu danego modelu. Nie zajmuje ono miejsca w ekwipunku.

### [14 kolejnych nadwozi z Blendera](series14-18-top.png) · [Dawne nadwozia z Godota](local.png)

| Rząd | Identyfikatory na nowej planszy |
| --- | --- |
| 1 | morawa, iskra, trakt, wektor, step |
| 2 | kropla, odra, mewa, bosto, garbuska |
| 3 | stolica, vistula, tarpan, puszcza |

Kolejność na archiwalnej planszy `local.png`

| Rząd | Identyfikatory |
| --- | --- |
| 1 | mewa, bosto, garbuska, stolica, vistula, tarpan, puszcza |
| 2 | kropla, odra, trakt, morawa, step, iskra, wektor |

### [23 pozostałe pojazdy](base.png)

| Rząd | Identyfikatory |
| --- | --- |
| 1 | pickup, van_small, van, minibus, box_truck, tipper, timber, curtain |
| 2 | fire_truck, garbage, bus, tractor_old, tractor_big, moto_sport, moto_old, scooter |
| 3 | bicycle, camper, high_van, flatbed, tanker, recovery, junak |

Skrypt podglądu zapisuje plansze w tym katalogu. Zrzuty porównawcze sprzed zmian pozostają bez zmian.

```powershell
$godot = 'E:/Godot_double/Godot_v4.7.2_double.console.exe'
& $godot --path game --resolution 1240x1000 --disable-vsync --script res://tests/preview_coachwork.gd -- --shapes
& $godot --path game --resolution 1240x1000 --disable-vsync --script res://tests/preview_coachwork.gd -- --other
```

## Pierwsza seria

[Przód](front.png) · [Widok z góry](top.png) · [Tył](rear.png) · [Drzwi](doors.png)

Zrzuty pochodzą ze sceny podglądowej Godota z wyłączonym zużyciem lakieru. Na torze wybierz Brzdąca, Bąka lub Żar 79.

| Model | Nadwozie w Blenderze | Dane Godota |
| --- | --- | --- |
| Brzdąc | [brzdac.blend](../../../tools/brzdac.blend) | [brzdac.json](../../../game/data/coachwork/brzdac.json) |
| Bąk | [zuk_a.blend](../../../tools/zuk_a.blend) | [zuk_a.json](../../../game/data/coachwork/zuk_a.json) |
| Żar 79 | [zar.blend](../../../tools/zar.blend) | [zar.json](../../../game/data/coachwork/zar.json) |

Skrypt [coachwork.py](../../../tools/coachwork.py) tworzy siatki w Blenderze 5.3. Uruchomienie z katalogu repozytorium nadpisuje trzy pliki Blender i odpowiadające im dane gry. Ręczne zmiany w plikach Blender trzeba wcześniej zachować osobno.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' --background --factory-startup --python-exit-code 1 --python tools/coachwork.py
```

Godot wczytuje z JSON współrzędne, trójkąty oraz role materiałów. Każdy model zawiera nadwozie i lewe drzwi. Gra odbija drzwi na drugą stronę, wyodrębnia klosze lamp i dodaje koła, zderzaki, lusterka oraz uproszczone wnętrze. W seriach 1–3 wymiary zawiasów i klamek są w `VehicleBody.COACHWORK`. Od serii 4 generator zapisuje te wymiary w polu `layout` lewych drzwi w JSON, a w `VehicleBody.COACHWORK` znajduje się numer serii.

## Druga seria

[Przód](series2-front.png) · [Widok z góry](series2-top.png) · [Tył](series2-rear.png) · [Drzwi](series2-doors.png) · [Porównanie efektów przy kołach](tyres.png)

| Model | Inspiracja | Nadwozie w Blenderze |
| --- | --- | --- |
| Klin II | Volkswagen Golf II | [polo.blend](../../../tools/polo.blend) |
| Szlak 5 Sedan | Volkswagen Passat B5 | [szlak_s.blend](../../../tools/szlak_s.blend) |
| Mewa Sport | Syrena Sport | [sport.blend](../../../tools/sport.blend) |

Aby wygenerować drugą serię, dopisz do polecenia Blendera powyżej `-- --series2`. Ta opcja zapisuje wyłącznie drugą trójkę nadwozi i ich dane gry. Na podglądzie efektów wymuszono od lewej poślizg na suchym asfalcie, rozprysk na mokrym i kurz na polu.

## Trzecia seria

[Przód](series3-front.png) · [Widok z góry](series3-top.png) · [Tył](series3-rear.png) · [Otwarte drzwi](series3-doors.png)

Na zrzutach z Godota od lewej stoją kolejno trzy auta z tabeli.

| Model | Nadwozie w Blenderze | Dane Godota |
| --- | --- | --- |
| Klin VII | [klin.blend](../../../tools/klin.blend) | [klin.json](../../../game/data/coachwork/klin.json) |
| Szlak 5 Kombi | [szlak.blend](../../../tools/szlak.blend) | [szlak.json](../../../game/data/coachwork/szlak.json) |
| Szlak 9 Kombi | [szlak_x.blend](../../../tools/szlak_x.blend) | [szlak_x.json](../../../game/data/coachwork/szlak_x.json) |

Dopisz do polecenia Blendera z pierwszej sekcji `-- --series3`, aby nadpisać wyłącznie modele i dane trzeciej serii. Funkcja `long_roof` w generatorze określa profile nadwozi oraz położenie osi, zawiasów i klamek.

## Serie 4–13

[Przód](series4-13-front.png) · [Tył](series4-13-rear.png) · [Drzwi](series4-13-doors.png)

Na zrzutach każdy rząd zawiera dwie serie. Czytaj od lewej do prawej, zaczynając od góry. Linki w tabeli otwierają pliki Blendera. Pliki JSON o tych samych nazwach są w [katalogu danych gry](../../../game/data/coachwork/).

| Seria | Pierwszy model | Drugi model | Trzeci model |
| --- | --- | --- | --- |
| 4 | [bis](../../../tools/bis.blend) | [piatka](../../../tools/piatka.blend) | [szostka](../../../tools/szostka.blend) |
| 5 | [tik](../../../tools/tik.blend) | [lipa](../../../tools/lipa.blend) | [zajac](../../../tools/zajac.blend) |
| 6 | [beskid](../../../tools/beskid.blend) | [plus](../../../tools/plus.blend) | [mis](../../../tools/mis.blend) |
| 7 | [kant](../../../tools/kant.blend) | [kant_k](../../../tools/kant_k.blend) | [jamnik](../../../tools/jamnik.blend) |
| 8 | [borewicz](../../../tools/borewicz.blend) | [mazur](../../../tools/mazur.blend) | [stratos](../../../tools/stratos.blend) |
| 9 | [mazur_s](../../../tools/mazur_s.blend) | [mazur_k](../../../tools/mazur_k.blend) | [bursztyn](../../../tools/bursztyn.blend) |
| 10 | [fala](../../../tools/fala.blend) | [fala_s](../../../tools/fala_s.blend) | [kropka](../../../tools/kropka.blend) |
| 11 | [szosa](../../../tools/szosa.blend) | [perla](../../../tools/perla.blend) | [smuga](../../../tools/smuga.blend) |
| 12 | [bawaria](../../../tools/bawaria.blend) | [morawa_rs](../../../tools/morawa_rs.blend) | [luk](../../../tools/luk.blend) |
| 13 | [grot](../../../tools/grot.blend) | [zar_am](../../../tools/zar_am.blend) | [stolica_gt](../../../tools/stolica_gt.blend) |

### Regeneracja i kontrola

W poleceniu Blendera z pierwszej sekcji dodaj na końcu `-- --series4-13`, aby nadpisać 30 plików Blender i odpowiadające im dane w grze. Dla pojedynczej serii użyj jej numeru, np. `-- --series7`. Wcześniej zachowaj ręczne poprawki w osobnym pliku.

Poza Stolicą GT i Morawą RS funkcja `fleet_body` pobiera parametry z `VehicleModels.LOCAL_MODELS`. Po zmianie skali pojazdów w grze sprawdź przeliczniki długości, wysokości i promienia kół w generatorze. Funkcja `fascia` odpowiada za grill i lampy. Kolory podglądowe w skrypcie Godota odpowiadają kolorom z Blendera.

Zrzuty z katalogu głównego projektu można odtworzyć poleceniem

```powershell
& 'E:/Godot_double/Godot_v4.7.2_double.console.exe' --path game --resolution 1400x1000 --disable-vsync --script res://tests/preview_coachwork.gd
```

## Serie 14–18

[Przód](series14-18-front.png) · [Tył](series14-18-rear.png) · [Z góry](series14-18-top.png) · [Otwarte drzwi](series14-18-doors.png) · [Malowania](series14-18-liveries.png)

| Seria | Pierwszy model | Drugi model | Trzeci model |
| --- | --- | --- | --- |
| 14 | [morawa](../../../tools/morawa.blend) | [iskra](../../../tools/iskra.blend) | [trakt](../../../tools/trakt.blend) |
| 15 | [wektor](../../../tools/wektor.blend) | [step](../../../tools/step.blend) | [kropla](../../../tools/kropla.blend) |
| 16 | [odra](../../../tools/odra.blend) | [mewa](../../../tools/mewa.blend) | [bosto](../../../tools/bosto.blend) |
| 17 | [garbuska](../../../tools/garbuska.blend) | [stolica](../../../tools/stolica.blend) | [vistula](../../../tools/vistula.blend) |
| 18 | [tarpan](../../../tools/tarpan.blend) | [puszcza](../../../tools/puszcza.blend) | — |

### Regeneracja i podgląd

Pierwsze polecenie nadpisuje tylko te 14 plików Blendera i ich [dane JSON](../../../game/data/coachwork/). Aby wygenerować jedną serię, zastąp `--series14-18` np. przez `--series16`. Drugie polecenie zapisuje pięć plansz w tym katalogu.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' --background --factory-startup --python-exit-code 1 --python tools/coachwork.py -- --series14-18
& 'E:/Godot_double/Godot_v4.7.2_double.console.exe' --path game --resolution 1500x1000 --disable-vsync --script res://tests/preview_coachwork.gd -- --fleet14
```

`fleet_body` pobiera wymiary z `LOCAL_MODELS`. Rozstaw osi wynosi 61% długości auta po przeskalowaniu w poziomie przez 1,14. Promień bazowy opony dla stylów `field` i `panel` wynosi 0,35 m. W pozostałych autach to 17% szerokości przed skalowaniem, w granicach 0,25–0,32 m. Mnożnik promienia wynosi `(1 + 1,85 × 1,09) / 2`. Nadkole ma 46 mm luzu względem opony.

`traditional_body` buduje zaokrąglone błotniki i opadający tył Garbuski, osobny bagażnik Stolicy oraz długi dach Vistuli. Bosto i Tarpan mają pełne boki przestrzeni ładunkowej. Zapas Stepa, lampy dachowe Odry i właz Puszczy są częścią siatki. Licząc trójkąty całego nadwozia w grze, do korpusu dodaj dwukrotność liczby trójkątów lewych drzwi.

### Malowania

Na [planszy malowań](series14-18-liveries.png) pierwsze cztery rzędy to Szlak, Klin, Morawa i Wektor. Kolumny pokazują kolejno `taxi_w`, `taxi_y`, `taxi_k`, `taxi_mint`, `police` i `school`. W ostatnim rzędzie stoją Iskra w wersjach `police` i `patrol`, policyjne Szlak i Klin z otwartymi drzwiami oraz Trakt w wersjach `police` i `patrol`.

`VehicleBody.entry_meshes` przechowuje jedną parę siatek dla każdego modelu i malowania. Pasy w kolorze `paint2` i szachownice powstają z przyciętych trójkątów lakieru. Wzór na drzwiach obraca się razem z nimi po obu stronach auta. Wysokość znaku i podstawy belki wynika z przecięcia pionowego promienia z dachem. Sama belka pozostaje osobnym elementem sterowanym przez `Vehicle`.

## Brzdąc

Sylwetka nawiązuje do wczesnego Fiata 126p. Bazowe wymiary przed skalowaniem gry to 3,054 m długości, 1,377 m szerokości i 1,84 m rozstawu osi według [danych wersji 600](https://www.automobile-catalog.com/make/polski_fiat/126_p/126_p/1976.html). Wygląd, przebieg momentu obrotowego i rozkład masy są dostosowane do gry. W Blenderze opcja `-- --brzdac` odtwarza tylko ten model. W podglądzie Godota opcja `-- --brzdac` pokazuje dwa ujęcia, a `-- --series1` odtwarza zrzuty pierwszej trójki.

## Prowadzenie i detale

Tabela `ROAD_TUNING` w [vehicle_models.gd](../../../game/scripts/vehicles/vehicle_models.gd) określa skręt, przyczepność, reakcję nadwozia na obrót, hamulce, czas zmiany biegów, przyspieszenie i oś napędową. Funkcja `_road_tuning` ustala też położenie środka masy i parametry silników. W generatorze nadwozi serii 4–18 tabela `profiles` określa kształt i wyposażenie modeli budowanych przez `fleet_body`.

Kontrola prowadzenia w Godocie z katalogu projektu

```powershell
& 'E:/Godot_double/Godot_v4.7.2_double.console.exe' --headless --path game --fixed-fps 60 --script res://tests/test_vehicle_models.gd
& 'E:/Godot_double/Godot_v4.7.2_double.console.exe' --headless --path game --fixed-fps 60 --script res://tests/test_handling_feel.gd -- --coachwork
```
