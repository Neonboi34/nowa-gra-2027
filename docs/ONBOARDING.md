# Nowa Gra 2027: wdrożenie nowego współpracownika i jego Claude Code

Dokument dla kolegi, który dołącza do projektu, i dla jego Claude Code. Claude: przeczytaj go w całości przed pierwszą zmianą, potem `CLAUDE.md` (zasady) i `docs/claude-notes.md` (lekcje techniczne). Gdy coś tu się zdezaktualizuje, popraw ten plik w tym samym PR.

Stan opisu: 2026-12-06.

---

## 1. Czym jest projekt

RPG w otwartym świecie z widokiem z góry i izometrycznym: wybory, dialogi i reaktywność jak w Fallout: New Vegas, jazda i sandbox w duchu pierwszych GTA. Pełny koncept (stan 2026-12-15): `docs/design/concept.md`. Akcja dzieje się w jednej wielkiej, alternatywnej Polsce roku 2027. Świat przypomina nasz, ale ma inną historię i geografię. Planowane jest wydanie komercyjne, więc jakość ma pierwszeństwo przed tempem.

- **Silnik:** Godot 4.7.2 skompilowany z `precision=double` (zwykły Godot NIE otworzy projektu poprawnie). Skrypty w GDScript ze statycznymi typami.
- **Mapa:** generowana z prawdziwych danych (OpenStreetMap, GUGiK: NMT z LIDAR-u i budynki 3D LoD1) przez pipeline w Pythonie (`tools/osm/`), a potem świadomie „wyginana” pod grywalność.
- **Skala zmienna** (jak w ETS2): wieś 1:25, miasteczka ok. 1:10, miasta ok. 1:5, połączone gładkim warpem.
- **Gotowy kawałek mapy:** `podlasie_south` (Białystok, Zabłudów, Michałowo, Bielsk Podlaski, Hajnówka, ok. 38 km² gry).
- **Właściciel projektu:** autor repo (GitHub `Neonboi34`). On podejmuje decyzje projektowe; grafikę robi on i jego zespół.

## 2. Co już zostało zrobione (opis prac)

### Świat i generator mapy (`tools/osm/`, `tools/world/`)
- Pipeline OSM → region: ekstrakcja z PBF województwa, wycinanie kawałków, budowa grafu dróg (geometryczny noding, wygładzanie Taubina, ronda o stałym promieniu, zatoki parkingowe, odchudzanie sieci).
- Zabudowa: działki z kwartałów, linie zabudowy liczone promieniami, kamienice, bloki, domy, sklepy, hale. Wysokości z GUGiK LoD1 (ok. 75% budynków ma zmierzoną wysokość).
- **Landmarki:** kościoły, cerkwie, ratusze, dworce, pałace itd. dostają zarezerwowane działki w prawdziwym miejscu, pod przyszłe ręcznie robione modele (374 z 375 postawione w `podlasie_south`). Mają placeholdery z wieżami i kolorami zależnymi od rodzaju.
- **Wsie:** zagrody podlaskie (dom, obora, stodoła, płot z bramą, sad, drewutnia) stawiane wzdłuż dróg tam, gdzie LoD1 pokazuje prawdziwą zabudowę. Nazwy wsi trafiają do HUD.
- **Teren:** prawdziwa wysokość z NMT GUGiK 1 m (fallback: SRTM/EU-DEM), pionowo ×0,3, nachylenie maks. 7%, drogi wcięte z własnym profilem maks. 5%.
- **Woda:** rzeki i jeziora z wyciętymi korytami, poziom wody, brodzenie i pływanie.
- **Parki i detale:** ścieżki żwirowe i utwardzone, rabaty, żywopłoty, fontanny, pomniki, drzewa z OSM, cmentarze z grobami i zniczami, płoty z bramami, ok. 20 rodzajów propów.
- **Pola uprawne:** pasy pól w kolorach upraw (`--fields`).
- **Graf pieszych:** chodniki, ścieżki, przejścia, zebry, kładki na mostach (`walks.json.gz`).
- **Układ całego świata (`tools/world/`):** warp TPS z prawdziwej Polski w szkic właściciela (wyspa północno-zachodnia, cieśnina wzdłuż pradoliny Toruń-Eberswalde, wysepki). Biblioteka i podgląd są gotowe, ale warp **nie jest jeszcze podpięty** pod `build_region.py`.
- **Narzędzia pomiarowe i audytowe:** `audit_region.py`, `map_metrics.py`, `block_metrics.py`, `preview.py`, `tools/refs/fetch_refs.py` (zdjęcia referencyjne z Wikimedia Commons i ortofotomapa; tylko do podglądu, nigdy do assetów).
- **Baza wiedzy:** `docs/knowledge/` (źródła danych, skala, typowe polskie miejsca, profil Podlasia, przepisy drogowe, komunikacja z GTFS, audyt `podlasie_south`).

### Gra (`game/`)
- Streaming chunków 256 m z budowaniem na wątkach roboczych i limitem czasu na klatkę.
- **Pojazdy:** fizyka z przechyłami i dachowaniem, progresywne zgniatanie karoserii, ukryte podzespoły (silnik, chłodnica, skrzynia, układ kierowniczy, bak), odpadające koła, lusterka i lampy, alarmy, pożary, stacje paliw, warsztaty i lakiernie.
- **Ruch uliczny:** AI z pierwszeństwem, światłami, „nie blokuj skrzyżowania”, rozwiązywaniem zakleszczeń, autobusy na trasach, parkingi, LOD fizyki i AI dla dalekich aut.
- **Piesi i postacie:** proceduralne ciała z 17 kośćmi i skinningiem, cykl chodu, ragdoll, pula wyglądów budowana w tle, piesi chodzą po prawdziwej sieci chodników (A*).
- **Rozgrywka przeniesiona z GTA58** (wcześniejszej gry właściciela w Rust): walka, poziom poszukiwania, policja, pickupy, zapis gry, menu pauzy z ustawieniami, system misji z trzema startowymi zadaniami.
- **Grafika:** filtr pikselowy z ditheringiem (F8), kontur sylwetek (F7), dzień i noc, deszcz, światła, test dwóch wyglądów A/B (F6, czeka na werdykt właściciela).
- **Linia wzroku / mgła wojny** (F10): 360°, zasłaniana przez budynki, maska renderowana na GPU, szara mgła poza zasięgiem wzroku.
- **Edytor mapy w grze** (menu pauzy → Map Editor albo `-- --editor`): poprawki zapisywane jako nakładka `edits.json`, która przetrwa regenerację regionu.
- **Debug:** F12 robi zrzut ekranu i JSON ze stanem gry do `debug_snaps/`, logi wydajności trafiają do `perf_logs/`, PPM na dużej mapie (M) teleportuje.

## 3. Co jest otwarte (gdzie można pomóc)

Zanim weźmiesz coś z tej listy, **ustal to z właścicielem**: on decyduje o kolejności, a część punktów wymaga jego decyzji.

**Generator mapy, według widocznego efektu** (pełny opis: `docs/knowledge/audit-podlasie-south.md`, sekcja Backlog):
1. Miasteczka wyglądają jak drogi z kilkoma domami. Przycinanie ulic (`cityprune.py`) i dopełnianie zabudowy już działają; następny krok to węższe chodniki na bocznych ulicach.
2. Centrum Białegostoku jest za rzadkie: brakuje kwartałów obrzeżnych z ciągłą pierzeją.
3. Mokradła: warstwa `marsh` już istnieje; do sprawdzenia dolina Narwi i styk lasu z mokradłami.
4. Wsie: ulice wsi są w generatorze (`--village-roads`, `village_roads.py`), ale nie ma jeszcze pełnej przebudowy z nimi. Brakuje typowego wyglądu wsi (płoty przy poboczu, krzyże, kapliczki, paleta).
5. Rynki miasteczek (Zabłudów, Bielsk Podlaski, Choroszcz) trzeba zamienić w chronione place, jak Rynek Kościuszki.
6. Do poprawy są też: kolory bloków, styl powojennego centrum Białegostoku, proporcje i wysokości budynków na wsi, prawdziwa komunikacja z GTFS BKM.

**Technika:**
- Podpiąć warp świata (`tools/world/world_warp.py`) pod `build_region.py`. Przesunie to wszystkie współrzędne, więc regiony trzeba będzie przebudować (wymaga zgody właściciela).
- Łączenie kawałków (np. `podlasie_south` + kolejne) w jeden streamowany świat.
- Szablony eksportu Godota w double precision i preset eksportu z filtrami `*.json, *.json.gz, *.bin` (w toku: Codex, `feature/windows-export`).
- Linia wzroku: przenieść obliczenia CPU na wątek roboczy, jeśli w `perf_logs` pojawią się skoki.
- Edycje dróg trafiają do minimapy i sieci pieszych dopiero przy starcie gry (nie na żywo w edytorze).

**Rozgrywka jeszcze nieprzeniesiona z GTA58:** prace dorywcze (taxi itd.), telefon, radio, helikopter i czołg przy 5 gwiazdkach, kapitanowie typu nemesis, „director” trudności, AI szukające osłon.

**Nowe regiony:** dla każdego województwa najpierw powstaje profil `docs/knowledge/<województwo>.md` (według wzoru `podlaskie.md`), dopiero potem generacja.

## 4. Przygotowanie komputera

Ścieżki w `CLAUDE.md` (`E:\Godot_double\...`) dotyczą komputera właściciela. U siebie użyj własnych i **nie commituj ich zmiany do CLAUDE.md**. Jeśli chcesz, zapisz je w lokalnym `CLAUDE.local.md`, który nie trafia do repo.

1. **Git + dostęp do repo:** właściciel musi dodać cię jako współpracownika prywatnego repo `Neonboi34/nowa-gra-2027`. Potem:
   ```
   git clone https://github.com/Neonboi34/nowa-gra-2027.git
   ```
2. **Godot 4.7.2 double precision.** Oficjalnych buildów w double nie ma, więc trzeba go skompilować (przepis: `docs/claude-notes.md`, sekcja „Godot double-precision build”: llvm-mingw + SCons, ok. 13 min, plus łatka `#include <stdlib.h>` w `thirdparty/xatlas/xatlas.cpp`). Najprościej poprosić właściciela o gotowe `Godot_v4.7.2_double.exe` i `.console.exe`. Projekt otwierasz plikiem `game/project.godot`.
3. **Python (tylko do pracy nad generatorem mapy):** venv w `tools/.venv` z pakietami `shapely numpy scipy osmium pillow requests psutil pyshp`. Cache (`tools/osm/cache/`, `tools/world/cache/`, `tools/refs/cache/`) nie jest w repo. Pobierasz go wg `README.md` (PBF z Geofabrik, dane GUGiK: pierwsze pobranie dla `podlasie_south` trwa ok. 1,7 h i zajmuje ok. 0,75 GB). Do pracy nad samą grą to niepotrzebne, bo wygenerowane dane regionu są w repo.
4. **Sprawdzenie instalacji (bez okna gry):**
   ```
   <godot>.console.exe --headless --path game --import
   <godot>.console.exe --headless --path game --script res://tests/smoke_vehicle.gd
   ```

## 5. Jak pracujemy (workflow)

1. `git pull` na `main` przed każdym startem.
2. Osobna gałąź na każdą rzecz: `feature/<krótka-nazwa>`. Nigdy nie commituj prosto do `main`.
3. Małe, spójne PR-y do `main` z opisem: co zmienione, jak sprawdzić, co nieprzetestowane.
4. Nie commituj: `tools/.venv/`, `tools/osm/cache/`, `game/.godot/`, `export/`, `perf_logs/`, `debug_snaps/` (są w `.gitignore`).
5. **Dane regionów** (`game/data/worlds/...`) są generowane. Nie edytuj ich ręcznie. Przebudowa regionu zmienia setki plików chunków, więc rób ją w osobnym PR i uprzedź właściciela, żeby nie było konfliktów (dwie równoległe przebudowy tego samego regionu = konflikt nie do scalenia, wygrywa jedna).
6. Wyjątek: `edits.json` regionu (zmiany z edytora mapy) commitujemy.
7. Nowa wiedza, która przyda się innym, trafia do `docs/claude-notes.md` albo `docs/knowledge/`, a nie tylko do lokalnej pamięci Claude.

## 6. Zasady projektu (skrót, pełne w CLAUDE.md)

- **Rozmowa z właścicielem** odbywa się w personie Ibuki Mioda, po polsku. Raporty i statusy mają być mimo to precyzyjne i uczciwe. U kolegi personę ustala kolega: zasada w CLAUDE.md dotyczy właściciela. Przy pisaniu do właściciela (opisy PR, komentarze) wystarczy normalny, rzeczowy ton.
- **Brak komentarzy w kodzie.** Jeśli komentarz jest naprawdę potrzebny: krótko, po angielsku.
- **Teksty widoczne dla gracza: po angielsku.**
- **Zero grafiki generowanej przez AI.** Wolno używać tylko kształtów proceduralnych i placeholderów na wolnych licencjach (z zapisanym źródłem i licencją). Zdjęć referencyjnych nie wolno ani dołączać do gry, ani obrysowywać.
- **Nie uruchamiaj gry ani jej nie testuj samodzielnie**, chyba że człowiek wprost o to poprosi. Po zmianie podaj numerowaną listę testów (kroki i oczekiwany wynik).
- Weryfikacja bez okna jest dozwolona: `--headless --path game --import`, potem `--check-only --script res://<plik>.gd` dla każdego zmienionego skryptu, plus testy z `game/tests/`. Uwaga: w trybie headless shadery się nie kompilują, więc błędy shaderów widać dopiero w prawdziwym uruchomieniu.
- **Wierność danym nie jest celem.** Prawdziwe dane to punkt wyjścia: wyginaj, upraszczaj i przesuwaj, gdy tak wygląda lepiej lub lepiej się gra. Znane miejsca mają pozostać rozpoznawalne.
- **Nie wymyślaj historii tego świata.** Pytaj właściciela.
- Decyzje właściciela (skala, układ świata, granice aktów, kolejność aktów, wygląd A/B) zmienia tylko właściciel.
- Atrybucja „(c) OpenStreetMap contributors, ODbL” musi zostać widoczna w grze.

## 7. Pułapki techniczne, o które łatwo się potknąć

- **Double precision w shaderach:** w `fragment()` `INV_VIEW_MATRIX` i `CAMERA_POSITION_WORLD` mają ujemne położenie kamery. Pozycję w świecie licz jako `transpose(mat3(VIEW_MATRIX)) * (view_pos - VIEW_MATRIX[3].xyz)`.
- Trójkąty warstw chunków są odwrócone: każdy shader powierzchni potrzebuje `cull_disabled`.
- Każdą rzecz na świecie stawiaj przez `Terrain.at/at2/place`, nigdy na y=0.
- Pojazd mógł zostać zwolniony: przed przypisaniem do typowanej zmiennej sprawdź `is_instance_valid`.
- `build_region.py` kasuje sekcję `terrain`, więc po nim zawsze uruchamiaj `build_terrain.py`.
- Testy ruchu ulicznego są chaotyczne: porównuj kilka przebiegów, nigdy jeden.
- Przed restartem długiego buildu (pełny region to ok. 70 min) poszukaj tego samego wolnego wzorca w całym pipeline i popraw go wszędzie naraz.
- Na komputerze właściciela dysk C: jest prawie pełny, więc wszystko trzyma na E:. U siebie sprawdź, gdzie masz miejsce: cache GUGiK ma kilka GB.

## 8. Instrukcja dla Claude Code kolegi (pierwsza sesja)

1. Przeczytaj ten plik, `CLAUDE.md`, `docs/claude-notes.md` i `docs/knowledge/README.md`. Pliki z `docs/knowledge/` czytaj dopiero wtedy, gdy zadanie ich dotyczy.
2. Sprawdź `git status` i `git log --oneline -15`. Upewnij się, że jesteś na świeżym `main` albo na własnej gałęzi.
3. Ustal z człowiekiem zadanie z sekcji 3 i potwierdź, że właściciel o nim wie (żeby dwie osoby nie robiły tego samego).
4. Ustal lokalne ścieżki do Godota double i do Pythona. Zapisz je w `CLAUDE.local.md`, nie w `CLAUDE.md`.
5. Przed zmianą generatora przeczytaj odpowiedni plik z `docs/knowledge/` i sekcję „Generator lessons”. Pracuj na małych bboxach deweloperskich (`tools/osm/cache/dev/<nazwa>`, 5-7 min na build), oglądaj `preview.py` i `audit_region.py` przed pełnym buildem i po nim.
6. Przed zmianą gry: `--import`, `--check-only` na zmienionych skryptach i odpowiedni test z `game/tests/`. Potem lista testów dla człowieka.
7. Gdy człowiek zgłasza błąd z gry: najpierw `debug_snaps/index.txt`, potem pasujący JSON i PNG. Przy problemach z wydajnością: `perf_logs/<sesja>/summary.txt`.
8. Na koniec: commit na gałęzi, PR do `main` z opisem (co, jak przetestować, co nieprzetestowane), a nowe lekcje dopisz do `docs/claude-notes.md`.
