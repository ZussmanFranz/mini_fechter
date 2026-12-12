# Symulacje 6 na 6 — rozdział 7

Seria mierzy zachowanie rzeczywistych postaci `fighter.tscn`, z kontrolerem AI,
percepcją, unikaniem kolizji, GOAP, walką i obsługą rozkazów. Nie zastępuje bitwy
modelem probabilistycznym. Kod w `mini-fechter/experiments/battles/` nie zmienia
scen ani reguł gry. Pomiarów FPS z rozdziału 6 **nie** wyznacza się na podstawie
tych przyspieszonych przebiegów.

## Powtórzenie pomiaru

W katalogu głównym repozytorium (Godot 4.7.2, GUT 9.7.1 dołączony do projektu):

```sh
godot --headless --path mini-fechter --import
godot --headless --path mini-fechter -s addons/gut/gut_cmdln.gd \
  -gtest=res://tests/experiments/test_battle_protocol.gd -gexit

out=$(mktemp -d)
echo "$out"
MF_BATTLE_MODE=all MF_BATTLE_OUT="$out/battles.csv" \
  godot --headless --fixed-fps 60 --path mini-fechter \
  -s addons/gut/gut_cmdln.gd -gtest=res://experiments/battles/test_battles.gd -gexit
```

- `MF_BATTLE_MODE`: `all` (305 bitew), `bravery` (100), `loyalty` (100),
  `sensitivity` (105) lub `smoke` (7 prób technicznych, nie komplet danych).
- `MF_BATTLE_OUT`: nowa, bezwzględna ścieżka do pliku CSV. Obok powstaje
  `battles_starts.csv` z pozycjami. Pliki `.part` nie są wynikami; po przerwaniu
  trzeba wybrać nową ścieżkę. Kontroluj kod zakończenia i wynik GUT.
- Fizyka działa z krokiem 1/60 s i skalą 1. `--fixed-fps 60` pozwala przeliczać
  czas gry bez czekania na zegar ścienny. Nie służy do mierzenia wydajności.

## Warunki i zmienne

A oznacza badaną bandę, a B punkt odniesienia, niezależnie od strony planszy.
Profile podano jako **(aggression, fear, loyalty)**.

| Seria | A | B | Powtórzenia |
|---|---|---|---:|
| `bravery` | odważna (1,5; 0,5; 1) | tchórzliwa (0,5; 1,5; 1) | 100 |
| `loyalty` | lojalna (1; 1; 1,5) | nieposłuszna (1; 1; 0,5) | 100 |
| `sensitivity` | dynamiczna (1 + 0,04 k; 1 − 0,04 k; 1) | kontrolna (1; 1; 1) | po 5 dla k = 0…20 |

W pierwszym eksperymencie (65) zmieniają się tylko agresja i strach.
W drugim (66) zmienia się wyłącznie lojalność: określenie drugiej grupy
jako nieposłusznej odnosi się do wartości `loyalty = 0,5`, nie do zmiany
strachu. W trzecim (70) 20 równych przyrostów po 0,04 daje 21 profili
z punktem początkowym włącznie, czyli 105 bitew. Zachowanie w trzeciej
serii tego samego podziału na sekcje co w dwóch pierwszych to decyzja
metodyczna pozwalająca utrzymać wspólne warunki porównania.

### Sprawdzenie zgodności z przeciwnikiem w grze

1. Test `test_actual_default_scene_enemy_roles` uruchamia oryginalną scenę
   `generated_town.tscn` z ziarnem 4. Bez adaptera eksperymentu sprawdza,
   które postacie wrogiej bandy są dowódcami sekcji, kogo eskortują
   pozostali oraz kto jest kapitanem.
2. W symulacji `match_level.gd` dziedziczy po `walkable_level.gd`.
   Na każdej ze stron pobiera konfigurację przez `_resolve_enemy_band()`
   i modyfikuje tylko współczynniki z tabeli. Wywołuje tę samą co gra
   procedurę `_spawn_team(..., false, config)` bez kapitana sterowanego przez
   gracza. Każda strona ma osobny obiekt `GangKnowledge`, aktualizowany przez
   odziedziczoną metodę `_physics_process`. Patrol pozostaje dostępny.
3. Gra sortuje punkty od przodu do tyłu względem kierunku marszu.
   `BandSetup.apply_stats` przydziela kapitanowi `captain_stats.tres`
   (zasięg komunikacji 700 px zamiast 380 px); `BandSetup.assign_squads`
   dzieli sześciu wojowników na sekcje po trzy osoby. Kapitan prowadzi
   pierwszą sekcję, a wojownik nr 4 drugą. Wszyscy mają po 100 HP, osiem
   akcji i siedem celów. Poza badanymi cechami konfiguracje odpowiadających
   sobie ról po obu stronach są jednakowe.
4. Obserwator odczytuje zarejestrowane przez grę postacie i rzeczywiste
   cele `EscortOrder.vip`, nie przypisuje sam par eskorty. Brak rozkazu
   oznacza lidera. Każdy start wymaga układu 1, 1, 1, 4, 4, 4 oraz
   dokładnie jednego kapitana, na pierwszej pozycji. Błędna konfiguracja
   zatrzymuje serię przed opublikowaniem CSV.

### Kontrolowana arena

- Płaska arena bez przeszkód wewnętrznych ma wymiary 640 × 480 px i środek
  w (0, 0). Ściany ograniczają obszar ruchu, siatka nawigacji kończy się
  18 px od krawędzi. W przeciwieństwie do zwykłej gry nie generujemy
  zabudowy ani sieci skrzyżowań: badamy starcie, nie szukanie się w mieście.
- Graf jednej ulicy ma pięć węzłów o współrzędnych X równych
  `−d, −d/2, 0, d/2, d` i wspólnej współrzędnej Y. Dla każdej bitwy
  `d` losowane jest z przedziału [262, 282] px, a Y z [−40, 40] px.
  `TownStartZones.build` generuje z obu końców właściwe strefy startu.
  Wojownicy są skierowani do środka. Odstęp w każdej kolumnie wynosi 42 px.
  Numer 1 stoi z przodu, numer 6 przy końcu ulicy. Pozycje są lustrzane.
- Lewa strona jest dodawana jako pierwsza, a profile zamieniają się stronami
  po każdej próbie. Daje to podział 50:50 w każdej serii stu prób; w serii
  wrażliwości 3:2 i 2:3 naprzemiennie (razem 53:52).
- Aby ograniczyć zależność od kolejności zadań, osobna mapa nawigacji
  w procesie testowym oblicza unikanie kolizji sekwencyjnie. Samo unikanie
  pozostaje włączone. Zmienione ustawienie zostaje przywrócone po teście,
  bez zapisu do pliku projektu.
- Ziarna generatora od 2026121200 do 2026121504 są unikalne, również przy
  uruchamianiu pojedynczej serii. Generator rozstawienia i generator gry
  są inicjowane osobno: odpowiednio `seed XOR 0x5EED1234` i `seed`. Po każdej
  próbie zatrzymywane są kontrolery ocalałych postaci i zerowany jest stan meczu.

## Pola i mianowniki

W `battles.csv` jeden wiersz odpowiada jednej bitwie. `step` to 0 poza analizą
wrażliwości, `trial` jest numerowany od 1 w obrębie wariantu. `side_a` to
`left` albo `right`. W `battles_starts.csv` dla każdego `seed` zapisano po
sześć wierszy: numer slotu (1…6) i rzeczywiste pozycje obu postaci w pikselach
przed pierwszym krokiem. `leader_slot_left` i `leader_slot_right` wskazują
numer rzeczywistego lidera (u lidera jego własny), zaś `is_captain_left`
i `is_captain_right` są flagami 0/1. Separatorem pól jest przecinek, a część
ułamkową oddziela kropka.

| Pola | Interpretacja |
|---|---|
| `winner` | `a` lub `b` po eliminacji przeciwnika; `draw` gdy nie żyje nikt; `timeout` gdy po 3600 taktach obie strony wciąż mają ocalałych. Eliminacja w ostatnim takcie ma pierwszeństwo. |
| `duration_s` | Liczba wykonanych taktów / 60. Czas przy limicie jest prawostronnie ocenzurowany; średnia obejmuje obserwację do 60 s, nie domniemany czas do rozstrzygnięcia. |
| `alive_*`, `hp_pct_*` | Liczba żywych oraz 100 × ich pozostałe HP / początkowe HP całej bandy na końcu obserwacji. Straty w osobach: 6 − liczba żywych. Straty procentowe: 100 × (6 − liczba żywych) / 6. |
| `plans_*`, `survive_plans_*` | Zdarzenia `plan_changed` z `is_found`, w tym pierwszy przyjęty plan oraz znalezione plany puste; osobno te z celem `Survive`. Nie liczymy nieudanych wyszukiwań ani powtórnej oceny bez zmiany kursu. |
| `alive_ticks_*`, `survive_ticks_*` | Sumy osobotaktów żywych agentów oraz żywych agentów z bieżącym celem `Survive`, próbkowane po każdym takcie fizyki. To inna miara niż udział planów. |
| `leaders_*`, `leaders_alive_*` | Liczba wyznaczonych liderów sekcji oraz liczba żywych liderów na końcu bitwy. Na każdą stronę przypadają dwaj liderzy we wszystkich scenariuszach. |
| `escort_distance_sum_*`, `escort_samples_*` | Suma odległości euklidesowych w pikselach i liczba obserwacji. Jedna próbka na takt dla każdej żywej eskorty z żywym własnym liderem. Brak takich par nie oznacza odległości zero. |

Odsetek zwycięstw ma w mianowniku wszystkie próby, również nierozstrzygnięte;
średnią liczbę ocalałych w zwycięstwach liczy się tylko dla wygranych danej
strony. Udziały planów, czasu w celu, przeżycia liderów i odległość od lidera
wyznacza się jako ilorazy sum odpowiednich liczników i mianowników. Przy zerowym
mianowniku wynik jest nieokreślony. Pięć bitew na punkt oznacza skok częstości
wygranych o 20 p.p.; linia trendu nie zastępuje obserwacji.

Dla każdego kroku eksperymentu 70 częstość zwycięstw zestawiamy z czasem
wygrania bitwy (`duration_s` wyłącznie w wygranych danej strony) oraz
liczbą strat (6 − `alive_*`, wszystkie próby). Każdą wielkość podajemy
osobno. Wariancję z próby obliczamy z mianownikiem n − 1 dla wskaźnika
zwycięstwa (1 za zwycięstwo, 0 w innym przypadku), czasu wygranej w s²
i liczby strat. Jeżeli w danym kroku strona wygrała jeden raz, wariancja
czasu wygranej jest nieokreślona. Przy braku zwycięstw nie ma również
średniego czasu wygranej. Limit 60 s nie jest czasem zwycięstwa.

## Kontrola powtarzalności

Do weryfikacji załączonych danych należy powtórzyć tryb `all` w nowym
procesie z nowym katalogiem wyników. Porównaj osobno obydwa pliki
`battles.csv` i obydwa `battles_starts.csv` (np. poleceniem `cmp`).
Nie należy łączyć wierszy z różnych trybów ani różnych wersji protokołu.
Powtórki kontrolne nie zwiększają liczby niezależnych obserwacji.

Podstawa: `devel` (`ae3ed35`), Arch Linux, AMD Ryzen 7 2700X,
Godot 4.7.2 (`ed1daf0bf`), GUT 9.7.1, tryb bezgłowy.

Pliki obejmują jeden przebieg `all`: 305 bitew i 1830 par pozycji początkowych.
Drugi proces na tym samym komputerze (osobne zestawy procesorów logicznych:
0–3 i 8–11 oraz 6–7 i 14–15) powtórzył serię w tej samej kolejności.
Oba pliki były identyczne bajt w bajt. W skróconej próbie `smoke` wszystkie
42 pary pozycji i role były zgodne z pełnym przebiegiem. Pięć z siedmiu
bitew trwało jednak inną liczbę taktów, a w trzech zmienił się zwycięzca.

Jedno z ograniczeń jest widoczne w `EscortOrder.get_move_target()`. Gdy
postać stoi na osi ruchu lidera, wybór flanki może zależeć od parzystości
`get_instance_id()`. Ziarno generatora nie ustala identyfikatorów obiektów.
Nie przypisujemy temu mechanizmowi wszystkich zaobserwowanych różnic.
Wyników z innej wersji gry lub innej kolejności prób nie należy zatem
traktować jako dokładnego odtworzenia serii.

Sumy SHA-256 załączonych plików:

```text
f381966a1cbc157923fa430683aacab76ee7e7753dc53b7af1b297ba8c1a4777  battles.csv
04c96d2a24219dd09814a9480865094d62f2a26e6fd24b6bbd835d0f73ea5886  battles_starts.csv
```
