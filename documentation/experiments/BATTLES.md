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
| `bravery` | odważna (1,8; 0,2; 1) | tchórzliwa (0,2; 1,8; 1) | 100 |
| `loyalty` | lojalna (1; 1; 1,8) | nieposłuszna (1; 1; 0,2) | 100 |
| `sensitivity` | dynamiczna (1 + 0,04 k; 1 − 0,04 k; 1) | kontrolna (1; 1; 1) | po 5 dla k = 0…20 |

**Zakres założeń.** Rozdział 7 ustala liczebności, porównywane cechy, rozkazy
w drugim scenariuszu oraz dokładny przebieg trzeciej serii. Konkretne kontrasty
w dwóch pierwszych seriach są **lokalnymi ustawieniami roboczymi**: wartości
graniczne z trzeciej serii zastosowano symetrycznie względem 1. Nie są to
potwierdzone wymagania liczbowe z kart zadań. Również geometria areny i limit
czasu stanowią jawne decyzje tego protokołu. Presety i limit można zmienić
w `protocol.gd`; po zmianie należy ponownie uruchomić całą zmienioną serię.

- Każda strona ma sześć takich samych postaci bez awansu kapitana. `BandConfig`
  i `BandSetup` różnicują tylko trzy współczynniki z tabeli. Pozostałe właściwości
  pochodzą ze wspólnej sceny (m.in. 100 HP na postać, 600 HP na stronę).
  Każdy agent dysponuje ośmioma akcjami i siedmioma celami.
- Tylko w serii `loyalty` każda strona tworzy dwie sekcje po trzy postacie:
  lider (slot 1 lub 4) i dwie eskorty z `EscortOrder`. Po śmierci lidera
  jego para eskort nie jest przypisywana innemu liderowi.
- Płaska arena bez przeszkód wewnętrznych ma wymiary 640 × 480 px; jej środek
  to (0, 0). Ściany ograniczają obszar ruchu, siatka nawigacji kończy się
  18 px od krawędzi. Brak danych o ulicach, więc patrol uliczny jest nieaktywny.
  W odróżnieniu od mapy miasta nie jest tu mierzony wpływ zabudowy ani eksploracji.
- Nominalne pozycje po prawej to (80, c), (120, c − 44), (120, c + 44)
  dla c = −72 i +72 px. Obie współrzędne każdego slotu mają niezależne
  przesunięcia z przedziału [−6, 6] px. Po lewej stosowane jest odbicie
  względem osi Y; obie strony patrzą ku środkowi planszy. Lewa strona jest
  dodawana jako pierwsza, a profile zamieniają się stronami co próbę.
  Daje to podział 50:50 w każdej serii stu prób; w serii wrażliwości 3:2
  i 2:3 naprzemiennie (razem 53:52).
- Aby ograniczyć zależność od kolejności zadań, osobna mapa nawigacji
  w procesie testowym oblicza unikanie kolizji sekwencyjnie. Samo unikanie
  pozostaje włączone. Zmienione ustawienie zostaje przywrócone po teście,
  bez zapisu do pliku projektu.
- Nasiona od 2026121200 do 2026121504 są unikalne, również przy uruchamianiu
  pojedynczej serii. Lokalny generator rozstawienia i generator używany przez grę
  są inicjowane osobno: odpowiednio `seed XOR 0x5EED1234` i `seed`. Po każdej
  próbie zatrzymywane są kontrolery ocalałych postaci i zerowany jest stan meczu.

## Pola i mianowniki

W `battles.csv` jeden wiersz odpowiada jednej bitwie. `step` to 0 poza analizą
wrażliwości, `trial` jest numerowany od 1 w obrębie wariantu. `side_a` to
`left` albo `right`. W `battles_starts.csv` dla każdego `seed` zapisano po
sześć wierszy: numer slotu (1…6) i rzeczywiste pozycje obu postaci w pikselach
przed pierwszym krokiem. Separatorem pól jest przecinek, dziesiętnym kropka.

| Pola | Interpretacja |
|---|---|
| `winner` | `a` lub `b` po eliminacji przeciwnika; `draw` gdy nie żyje nikt; `timeout` gdy po 3600 taktach obie strony wciąż mają ocalałych. Eliminacja w ostatnim takcie ma pierwszeństwo. |
| `duration_s` | Liczba wykonanych taktów / 60. Czas przy limicie jest prawostronnie ocenzurowany; średnia obejmuje obserwację do 60 s, nie domniemany czas do rozstrzygnięcia. |
| `alive_*`, `hp_pct_*` | Liczba żywych oraz 100 × ich pozostałe HP / początkowe HP całej bandy na końcu obserwacji. Straty: 100 × (6 − liczba żywych) / 6. |
| `plans_*`, `survive_plans_*` | Zdarzenia `plan_changed` z `is_found`, w tym pierwszy przyjęty plan oraz znalezione plany puste; osobno te z celem `Survive`. Nie liczymy nieudanych wyszukiwań ani powtórnej oceny bez zmiany kursu. |
| `alive_ticks_*`, `survive_ticks_*` | Sumy osobotaktów żywych agentów oraz żywych agentów z bieżącym celem `Survive`, próbkowane po każdym takcie fizyki. To inna miara niż udział planów. |
| `leaders_*`, `leaders_alive_*` | Liczba wyznaczonych liderów sekcji oraz liczba żywych liderów na końcu bitwy. Poza `loyalty` obie wartości są zerowe. |
| `escort_distance_sum_*`, `escort_samples_*` | Suma odległości euklidesowych w pikselach i liczba obserwacji. Jedna próbka na takt dla każdej żywej eskorty z żywym własnym liderem. Brak takich par nie oznacza odległości zero. |

Odsetek zwycięstw ma w mianowniku wszystkie próby, również nierozstrzygnięte;
średnią liczbę ocalałych w zwycięstwach liczy się tylko dla wygranych danej
strony. Udziały planów, czasu w celu, przeżycia liderów i odległość od lidera
wyznacza się jako ilorazy sum odpowiednich liczników i mianowników. Przy zerowym
mianowniku wynik jest nieokreślony. Pięć bitew na punkt oznacza skok częstości
wygranych o 20 p.p.; linia trendu nie zastępuje obserwacji.

## Kontrola powtarzalności

Na stanowisku testowym (Arch Linux, Godot 4.7.2, GUT 9.7.1) dwa krótkie
przebiegi tego samego scenariusza z domyślną mapą i wielowątkowym unikaniem
miały identyczne pozycje startowe, lecz ślady ruchu różniły się już w 10. takcie.
Po użyciu osobnej mapy z sekwencyjną obsługą unikania ślady obu przebiegów
zgadzały się we wszystkich 600 sprawdzonych taktach. Dwa następujące po sobie
testy `smoke` dały identyczne bajtowo pliki z wynikami i współrzędnymi.
To kontrola dla tej konfiguracji, nie gwarancja identycznej fizyki na innej
wersji silnika, platformie lub po zmianach w grze.

Aby zweryfikować nową serię, uruchom polecenie w dwóch niezależnych procesach,
zawsze z nowym katalogiem wyników. Porównaj osobno obydwa pliki `battles.csv`
i obydwa `battles_starts.csv` (np. poleceniem `cmp`). Powtórek kontrolnych
nie dolicza się do liczby niezależnych obserwacji.

## Dołączona seria pomiarowa

Podstawa: `devel` (`ae3ed35`), Arch Linux, AMD Ryzen 7 2700X,
Godot 4.7.2 (`ed1daf0bf`), GUT 9.7.1, tryb bezgłowy. Pliki zawierają
**jeden** pełny przebieg `all`: 305 bitew i 1830 par pozycji początkowych.
Powtórka nie zwiększa liczebności próby.

Ważna jest kolejność prób. Dla siedmiu wspólnych nasion między trybami
`smoke` i `all` pozycje startowe były identyczne, ale stwierdzono różnice
w 5 spośród 7 wierszy wynikowych. Samo nasiono nie wystarcza
do odtworzenia pojedynczego wyniku poza jego sekwencją. Do weryfikacji
załączonych danych należy powtórzyć `all`, bez łączenia oddzielnych serii.

Sumy SHA-256 (w katalogu z plikami CSV):

```text
d867724631a8c16666a637706786be242fc6e854e2da19128c8d6745040b53cf  battles.csv
e890de3866bd8625ed8d5e9b5b252642ed477e005eda2c180b938693c3bea753  battles_starts.csv
```
