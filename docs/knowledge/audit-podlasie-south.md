# Audit: podlasie_south vs reality (2026-11-29)

## Audyt aktualnej wersji `d7b38db` (2026-12-06)

Sprawdzono pliki regionu ładowanego przez `main.gd`, grafy ulic i ruchu pieszego, generator, zapisane zgłoszenia oraz podglądy 2D sześciu miejsc. Pomiary dotyczą 671 segmentów obecnych w repozytorium. Ocena przejazdu, zachowania AI i wyglądu w Godocie wymaga osobnego sprawdzenia w grze.

### Ulice i zabudowa

| Środek miejscowości | Bok okna (m gry) | Jezdnia | Chodniki | Budynki | Mediana szerokości kwartału |
|---|---:|---:|---:|---:|---:|
| Białystok | 500 | 16,0% | 11,6% | 18,9% | 59 m |
| Bielsk Podlaski | 440 | 19,8% | 13,2% | 11,6% | 55 m |
| Hajnówka | 400 | 17,3% | 10,0% | 7,5% | 35 m |
| Zabłudów | 300 | 15,5% | 8,2% | 6,3% | 30 m |
| Michałowo | 300 | 20,1% | 9,0% | 3,0% | 28 m |

Wyniki `block_metrics.py --cover` dla kwadratów wokół pozycji nazw miejscowości. Udziały podano dla poszczególnych warstw. Kwartały przecięte przez krawędź okna mogą zaniżać pomiar szerokości. Wcześniejsze wartości można porównywać bezpośrednio tylko dla tych samych okien i warstw.

- **P1. Michałowo, Hajnówka, Zabłudów i Bielsk.** Przycinanie ulic już działa. Kolejny krok to wybór czytelnej ulicy głównej, kilku łączników i dojazdów do celów, a potem dobór szerokości jezdni i chodników według roli ulicy. Początkowa szerokość chodnika w generatorze to 2,5 m. Po usunięciu zbędnej ulicy wykorzystać odzyskaną działkę pod pierzeję, podwórko, skrót lub plac. Sprawdzić skręt i mijanie pojazdów oraz dojście do wejść przed zatwierdzeniem wariantu.
- **P1. Białystok i rynek.** `region.json` zawiera plac Rynek Kościuszki. Dawne zgłoszenie o braku placu jest częściowo nieaktualne. Nadal trzeba ocenić pierzeje, dojścia, podwórka, strefy piesze i obsługę dostaw. Tam, gdzie oddzielne obrysy OSM rozbijają czytelną pierzeję, można je scalić lub przestawić, zostawiając widoczne przejścia i charakterystyczne budynki. Stosować profil architektury konkretnej dzielnicy zamiast jednolitego stylu śródmiejskiego.
- **P0. Kolizje i geometria.** Zgłoszenie o falującej ul. Kalinowskiego oraz przypadki uderzeń w obiekty przy skręcie wymagają pomiaru obrysu pojazdu na pełnym torze skrętu. Sprawdzać jezdnię, krawężnik, znak i drzewo w jednym teście, z autem zaparkowanym i bez niego. Wygładzić lub przesunąć oś krótkiego odcinka bądź przenieść wyposażenie, zależnie od przyczyny. Sam dystans od osi drogi jest niewystarczający. Ronda i zdublowane oznakowanie sprawdzać także przy podglądzie każdego typu skrzyżowania.
- **P0. Parkowanie i wjazdy.** Mickiewicza i Leśna Dolina to zgłoszone przypadki miejsc parkingowych przy skrzyżowaniach i w obszarze wjazdu. Krupniki są przypadkiem drogi bez wjazdu. Potwierdzić, czy nawierzchnia, graf jazdy i kolizja zgadzają się w tych punktach. W razie konfliktu połączyć drogi przed generowaniem zatok, rezerwując przejezdny wlot także po zaparkowaniu auta.

### Sieć piesza, wsie i transport

- **P0. Dostęp do celów.** Graf drogowy ma 23 nieskierowane składowe po pominięciu węzłów bez krawędzi. Główna zawiera 3 811 z 3 876 używanych węzłów. Po uwzględnieniu jednokierunkowości z drogi najbliższej startu do 18 węzłów w głównej składowej nie można dojechać, a z 8 nie można wrócić. Warto sprawdzić skupisko wokół (10890, −3415), uwzględniając ograniczenia skrętów i pasy w grze. Graf pieszy ma 96 nieskierowanych składowych, 8 898 węzłów, 11 943 krawędzie i 1 383 węzły stopnia 1. Ślepa uliczka, osobny park i ucięcie na brzegu mogą być poprawne. Sprawdzać konkretne pary start–cel oraz dojścia z ulicy do wejść, przystanków i mostów. Dla Pietraszy przejść od zrzutu do grafu i rozstrzygnąć, czy ścieżkę połączyć, usunąć, czy zakończyć wyraźnym celem. Rozkład pieszych sprawdzić w grze osobno.
- **P1. Brak struktury wsi.** Wstępny filtr poza strefami miejskimi zatrzymuje głównie drogi klasy `tertiary` i wyższe. `place=village` służy dalej m.in. do opisu miejsca, lecz sam wpis nie zapewnia ulicy. Przetestować zachowanie lub dobudowanie jednej głównej ulicy przez wieś, z ciągiem zagród, bramami i dojściem do miejscowego celu. Trześcianka ma najbliższy węzeł sieci pieszej ok. 667 m gry od punktu etykiety, więc warto zacząć tutaj. Sam odstęp od etykiety nie mierzy dostępności wszystkich budynków.
- **P1. Transport publiczny.** W danych jest 1 140 przystanków i jedna trasa autobusu. Dla kolejnego regionu sprawdzać dostęp pieszy, faktyczną obsługę przystanków i pętlę nawrotu. Dane rozkładowe mogą podpowiadać relacje. Linie w grze warto skrócić i połączyć z najważniejszymi celami. Osobno sprawdzić, czy stacje kolejowe są dostępne od strony ulicy.
- **P1. Ogrodzenia i dojścia.** Leśna Dolina i Krupniki to punkty kontroli nakładających się bram oraz ogrodzeń. Piaski i Skorupy to przypadki ścieżek przecinających budynki, wodę lub zmieniających nawierzchnię na krótkich odcinkach. Najpierw rezerwować przejście od ulicy do wejścia, potem generować ogrodzenia, bramy i wyposażenie. Zgłoszenie o otwieraniu furtki wymaga również sprawdzenia interakcji w Godocie.

  `audit_region.py` wykazał 23 wpisy bram przecinających chodnik o ponad 0,2 m i 25 par współliniowych elementów ogrodzenia nakładających się o ponad 0,3 m. Sprawdzone odcinki ogrodzeń nie wchodzą w jezdnię o ponad 0,2 m. Pomiar korzysta z uproszczonej geometrii 2D i liczy wpisy, więc bramy i pary wymagają weryfikacji przed uznaniem ich za błędy. W kontrolowanych kategoriach dekoracji nie znaleziono punktów w wodzie ani w odległości do 1,2 m. Podobnie dla pni drzew w odległości do 1,5 m.

  W całym regionie nakładanie żwiru i chodnika wynosi 0,1 m², a chodnika i jezdni 17,4 m². Osie znaków i pni nie wchodzą w pas do 1 m od krawędzi jezdni, lecz 1 754 z 1 758 znaków mieści się w odległości do 2 m. W kontroli zakrętów istotny jest pełny obrys pojazdu i przeszkody. Pomiar powierzchni w rzucie nie sprawdza przenikania nawierzchni przez teren.

### Teren, woda i charakter miejsc

- **P0. Mosty i brzegi.** Ostatni commit zawiera poprawki koryt, dopasowania nawierzchni do wysokości i łączenia kładek z mostami. Zgłoszenia z Prahy, Dubin i Suraża są punktami regresji. Przy każdym sprawdzić ciągłość nawierzchni, kolizję barierek, drogę pieszą po obu stronach, mokry i suchy brzeg oraz widoczność wody. Naddatki pozostają miejscem do sprawdzenia pod kątem brakującego cieku. Jeśli wąski ciek ma znaczenie dla orientacji, można go poszerzyć i przesunąć, zapewniając przejście lub bród.
- **P0. Strome przejścia przy korytach.** Raster terenu ma lokalne skoki 3,60 m na odcinku 4 m przy (15412, −3320) oraz 3,03 m przy (15852, −3476). W Prahy skok 2,85 m nadal występuje przy (15448, 8), obok punktu zgłoszenia. Pomiary pokazują różnicę dna i brzegu, a nie wysokość widocznego stopnia na jezdni. Zweryfikować przekrój, dojście i głębokość na widocznej powierzchni. Tam, gdzie gracz ma móc wydostać się z wody, zastosować łagodny odcinek brzegu lub konkretne wyjście.
- **P1. Mokradła i pola.** Generator ma już rozróżnienie otwartych mokradeł oraz pasy upraw. Aktualne segmenty zawierają 54 298 trójkątów warstwy `marsh`. Sprawdzić Narew i obszary styku masek lasu oraz mokradeł. Podgląd Kutowej pokazuje zielone wyspy przecinające równoległe pasy upraw. Do sprawdzenia pozostaje źródło ich kształtu: maski wykluczające, uproszczenie geometrii lub zachowane kępy. Zachować otwarte łąki i kierunek pasów pól. Poszerzać użyteczne miedze i dojazdy, a izolowane skrawki bez funkcji scalać z sąsiednimi polami.
- **P1. Rozpoznawalność i skala.** Dane zawierają 375 obiektów typu `landmark`. Sprawdzać wejście, sylwetkę widoczną z ulicy oraz otoczenie kościołów, dworców i placów. W Trześciance podgląd pokazuje wyodrębnione budynki pośród pól, bez czytelnej ulicy z ciągiem zagród. Zbyt ciasne obrysy można rozsunąć, przesunąć landmark w obrębie tego samego miejsca lub zmienić dojście. W parku odróżnić odcinek prowadzący do celu od ścieżki spacerowej z pętlą. Zagrodę i płoty przy ul. Surażskiej w Zabłudowie (14335, −1200) traktować jako punkt kontrolny wskazany przez właściciela.

  Dworzec PKP Hajnówka jest już w danych pod współrzędnymi `x=15409.15, z=1051.32`. Pozostaje ocena dojścia i osadzenia stacji w otoczeniu.
- **P1. Koszt streamingu.** W danych jest 538 168 drzew i 744 780 wpisów wyposażenia oraz dekoracji. To sumy dla regionu. W zapisanej krótkiej sesji z 2 grudnia nałożenie segmentu osiągnęło 201,83 ms, a budowa 13 segmentów na wątku roboczym miała średnią 767,7 ms. Log jest sprzed ostatnich poprawek. Powtórzyć tę samą trasę na bieżącym buildzie oraz wskazać najcięższe segmenty. Ustalać koszt osobno dla geometrii, dekoracji, kolizji i ruchu. Zagęszczać detal w miejscach widocznych i używanych przez gracza.

### Kryteria sprawdzenia następnego regionu

1. Przed pełnym buildem przejść małe próbki centrum, miasteczka, wsi i doliny z przeprawą. Zanotować trasy gracza i punkty orientacyjne, następnie dobrać geometrię. Dla odcinków przeznaczonych do jazdy i eksploracji mierzyć czas przejazdu i dojścia oraz liczbę sensownych zmian trasy.
2. Na każdej próbce zapisać pokrycie jezdnią, chodnikiem i zabudową, dostępność celów, kolizje w obrysie przejazdu, miejsca generowania pieszych oraz koszt budowy segmentów. Porównywać te same okna i scenariusze. Osobno oznaczać świadome odstępstwa z powodem związanym z grą.
3. Przed połączeniem dwóch sąsiednich obszarów wygenerować wspólny pas testowy. Sprawdzić wspólne końce dróg i chodników, wysokość terenu oraz poziom wody po obu stronach granicy. Zweryfikować ponowne nakładanie ręcznych zmian, bo klucze części obiektów zależą od współrzędnych i geometrii. Ustalić punkt połączenia z globalnym warpem, zanim powstaną dalsze ręczne poprawki.
4. Zapisywać parametry i źródła buildu wraz z wynikami, aby kolejne regiony startowały z mierzalną bazą. Raport globalnego warpu z lokalnego cache podaje zero załamań w próbkach i maksymalną anizotropię 22,24 na głównym lądzie. Przed użyciem warpu w grze trzeba sprawdzić zachowanie dróg, mostów i dzielnic także w obszarach największego rozciągnięcia.

Pomiary proporcji z tego audytu można odtworzyć z katalogu głównego repozytorium:

```powershell
tools/.venv/Scripts/python.exe tools/osm/block_metrics.py game/data/worlds/normal/podlasie_south 'Białystok:250' 'Bielsk Podlaski:220' 'Hajnówka:200' 'Zabłudów:150' 'Michałowo:150' --cover
```

Method: game preview (`preview.py`) next to a GUGiK orthophoto of the same place (`fetch_refs.py --latlon .. --ortho ..`), plus the coverage numbers in `scale-and-generation.md`. Pairs were made for Białystok centre, Bielsk Podlaski, Hajnówka, Zabłudów and Narew; Branicki Palace and garden in detail. Regenerate pairs after every generator change; the snippet is at the end.

## Fixed in this pass

- Branicki Palace: thin 3.5 m wings at 17.7 m with no windows -> grown 7 m wings, body 10.6 m, tower to 17.7 m, windows, mansard roof, palace colours.
- Branicki garden: grey dense paths -> real OSM layout: parterre beds (`flower`), fountains, statues, gravel paths, real trees; generated park paths skipped where OSM has paths.
- Landmarks: 374 of 375 placed (was 358), none under 40 m2, towers for tall parts, garden features block drifting landmark plots (Collegium Primum had landed on the parterre). Still missing: Dworzec PKP Hajnówka (no fit near its real spot; needed for rail, give it an open-land plot or a bigger radius).

## Backlog, ordered by visible impact

1. **Towns are roads with a few houses** (Bielsk, Hajnówka, Zabłudów, Michałowo): buildings 2-7% of the centre, paved 34-55%. Progress 2026-12-01: street pruning + city fill brought Bielsk to 15 % buildings / 39 % paved, Hajnówka 10 % / 33 %, Zabłudów 9 % / 30 % (scale-and-generation.md step 1); narrower sidewalks on minor streets are the next step. Real: dense rows of houses along every street. Buildings per km2 are already close to real (LoD1 comparison in scale-and-generation.md); the excess is street area, ~10x the real street density. Fix: street pruning by scale, narrower or no sidewalks on minor streets in towns, higher frontage target (see scale-and-generation.md steps 1-3).
2. **Białystok core is sparse**: 17% buildings vs real perimeter blocks; detached boxes with grey yards. Fix: same as 1, plus perimeter-block filling (continuous street wall on main streets of the core, courtyards inside), or a 1:3-1:4 core scale (owner decision).
3. **Wetlands render as forest**: the Narew valley (open wet meadows and sedge marsh in reality) is dark forest with trees. Cause: `build_region.py` `gen_trees` plants trees on `wetland` (step 9 m, chance 0.4) and the splat class `woods` is `forest.union(wetland)` (around `clips = {...}`). Fix: keep the OSM `wetland=*` subtype; `marsh|reedbed|wet_meadow` -> open grass/reed splat with reed and tussock props, no trees; `swamp` -> alder trees; `bog` -> sparse pines. `main.json` already keeps the subtype (podlasie_south: reedbed 496, untagged 170, wet_meadow 43, marsh 39, swamp 17, bog 10, tidalflat 7), so only about 4% of wetlands should have trees; untagged ones default to open.
4. **Fields are one flat green**: real countryside is long narrow strips in many colours. Fix: strip patches (min 8-12 m game width) along the real field direction with a crop palette (yellow rapeseed, gold grain, brown ploughed, green).
5. **Villages are missing their own streets** (worst case: Trześcianka, one of the region's iconic villages, is only its cerkiew standing in a field in game). The real village street is a minor road (`unclassified`/`residential`); the regional road DW685 runs ~260 m to the north. `main.json` from `extract_pbf.py` keeps only main road classes, so the village street never reaches the generator and `gen_villages` can only place farmsteads along the regional road, if at all. Fix: extract minor roads within ~600 m of every `place=village|hamlet` node, keep each village's main through-street (longest connected minor road through the place) as a game road at 1:25, then run `gen_villages` along it. Orthophoto pair: `tools/refs/cache/audit_trzescianka`. Scale of the problem (second full build, 2026-11-29): of 720 villages with at least 10 real LoD1 buildings within 300 m of the OSM place node, 82% have no game building within the matching 12 m game radius; within 1000 m real / 40 m game it is still 55% with none (real median 146 buildings, game median 0, p75 4).
5b. **Villages lack their street look**: houses are scattered boxes; reality (Trześcianka refs) is a straight road with a grass verge, picket fences at the verge edge, gable ends to the road at a tight rhythm, roadside trees, shrines and crosses. `gen_villages` has the farmstead pieces; add the verge-fence line, the rhythm, crosses at village entries and shrines at junctions; village house colours from the Podlasie palette.
6. **Roundabouts where there are none?** Zabłudów shows game roundabouts near the centre; verify against OSM (`junction=roundabout`) before assuming a bug.
7. **No real public transport yet**: bus loops are generated. BKM GTFS gives real lines and stops for Białystok (data-sources.md).
8. **Landmark drift**: about 30 landmarks needed the 60 m search radius (log "landmarks with reduced growth"), so they sit up to 60 m (300 m real at 1:5) from their real spot. Street pruning (1) would free space and let them sit closer.
9. **Placeholder looks for landmark kinds**: palaces/churches/cerkwie now have kind colours and towers, but specific icons (Farny twin spires, Hajnówka sobór curved roofs, St Nicholas cerkiew) need hand-made models from the art team; their plots are reserved.
10. **Building mix and heights off in towns and countryside**: game countryside has 186 bloki, 74 kamienice, 201 shops and 285 halls (more than 600 m game from Białystok and 400 m from the four towns; some may belong to Wasilków, Choroszcz, Supraśl), and median heights 1-4 m above LoD1. Real Podlasie towns: median 5 m, 2% above 15 m. Check the kind choice when LoD1 says low, and use BDOT10k building functions (data-sources.md) instead of guessing.
11. **Białystok core buildings have the wrong style**: game kamienice are flat-roofed tenements with cornices; the real postwar centre is mostly 1950s 3-4 storey buildings with hipped roofs and plain pastel facades (podlaskie.md, refs `bialystok_lipowa`). Add a region style rule: in the Białystok core, most "kamienica" get a hipped roof and 3-4 floors; keep the ornate flat-cornice look for the few real prewar tenements (LoD1 height and OSM `start_date`/heritage tags can tell them apart).
12. **Panel blocks are grey**: real bloki are insulated and painted in pastel bands or patterns. Give `blok` a retrofit palette (pastel bands per staircase section, occasional bold pattern) and brick-clad entrance canopies.
13. **Rynek Kościuszki is not a square**: the real market square is a long paved pedestrian plaza with the small town hall in the middle and continuous frontage around it; in game the town hall stands in a grey block crossed by roads, with other landmarks crowding where the plaza should be. Fix: treat `place=square`, `highway=pedestrian` areas and `area:highway=pedestrian` polygons as protected plazas (paved layer, benches, lamps, no filler, no landmark drift onto them except the landmarks that really stand there), and give their edges continuous frontage. Same for town rynki in Zabłudów, Bielsk Podlaski, Choroszcz.

14. **Owner snaps still open, need a generator change and a rebuild** (checked 2026-12-03): wavy carriageway at ul. Kalinowskiego, Bialystok (12281, -2899); round empty grass patches inside strip fields at Kutowa (15403, -138); dead-end forest and meadow paths at Pietrasze (12716, -3764), where too many pedestrians also spawn.

## Regenerating a pair

```
python tools/osm/preview.py game/data/worlds/normal/podlasie_south out_game.png --center <gx>,<gz> --size <m> --scale <800/size>
python -I tools/refs/fetch_refs.py --latlon <lat>,<lon> --name audit_<place> --ortho <half m> --ortho-px 800 --no-photos
```
Game size vs ortho half size: ortho half = game size / 2 * scale denominator (1:5 city -> x5, 1:10 town -> x10, 1:25 countryside -> x25). Game centres of towns are in `region.json` `places`.
