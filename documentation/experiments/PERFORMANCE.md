# Rozdział 6. Wpływ przesunięcia fazy na pracę planera GOAP

Badanie porównuje zmianę harmonogramu przy **tej samej liczbie wywołań**
`GoapPlanner.plan_best`. Nie jest to pomiar zwykłej walki ani liczby klatek
na monitorze gracza. Nie zmieniono kodu gry, głównej sceny ani jej ustawień.

## Odtwarzanie

Z katalogu głównego repozytorium (Linux, Godot 4.7.2, Python 3.9+, Bash, taskset, timeout,
xvfb-run z xauth, Vulkan Mesa/Lavapipe; dla dodatkowego profilu CPU także
architektura x86_64 i kompilator C11 dostępny jako `cc`):

```bash
exp=mini-fechter/experiments/performance

# Kontrola zapisanych wyników, bez uruchamiania silnika i zapisu plików
python3 -B "$exp/analyze.py" documentation/experiments --check
python3 -B "$exp/timeline.py" documentation/experiments --check
python3 -B -m unittest discover -s "$exp" -v

# Próba techniczna: osiem okien, bez tworzenia tabel z wynikami
bash "$exp/run.sh" documentation/experiments/pilot-local --pilot

# Właściwe badanie: 160 okien, około 7 minut
bash "$exp/run.sh" documentation/experiments/run-local

# Osobny profil CPU: po jednej parze dla 5 i 25 agentów
bash "$exp/run.sh" documentation/experiments/profile-local --profile
```

Skrypt wymaga **nowych** katalogów wyjściowych, aby nie nadpisać wyników.
Na innym komputerze można ustawić `CPUSET` i `LVP_ICD` zgodnie z topologią
procesora i położeniem sterownika. Nie porównywać bezpośrednio wartości FPS
między różnymi konfiguracjami. Przed serią należy zakończyć inne obciążające
zadania. Po błędzie trzeba sprawdzić komunikaty silnika i powtórzyć całą
serię w nowym katalogu, nie uzupełniać pojedynczych okien.

Silnik usuwa opcję `--fixed-fps` z argumentów widocznych w GDScript.
Dlatego po serii, w której użyto zwykłego zegara, dodano kontrolę
argumentów własnego procesu w `/proc/self/cmdline` przed otwarciem pliku
wynikowego. Testy kontrolne obejmują odrzucenie trybu bez renderowania
i zegara wymuszonego; nie zmieniono mechanizmu samego pomiaru.

## Stanowisko pomiarowe

- Wersja bazowa: `ae3ed358bd5fe10c38a0f38269c3cce5cee84282`.
- Arch Linux, AMD Ryzen 7 2700X, 16 GB RAM. Koligacja procesu: logiczne CPU
  4–7 i 12–15, czyli cztery rdzenie fizyczne z SMT. Nie rezerwowano rdzeni
  wyłącznie dla programu ani nie zmieniano ustawień zasilania komputera.
- Godot 4.7.2 stable (pakiet Arch Linux), fizyka 60 Hz, skala czasu 1,
  renderowanie Forward+ przez Vulkan 1.4, Mesa 26.3.1, llvmpipe
  (LLVM 23.1.5, 256 bitów, `LP_NUM_THREADS=3`), dźwięk Dummy.
- Wirtualny ekran X11 (Xvfb), okno 1280 × 720, bez limitu FPS i VSync.
  Tryb `--headless` służy wyłącznie do importu zasobów. Samą scenę
  uruchomiono z aktywnym renderowaniem, **bez** `--fixed-fps`.
  Liczba wywołań `frame_post_draw` musi odpowiadać przyrostowi
  `Engine.get_frames_drawn()`. Nie jest to test wydajności sprzętowej karty
  graficznej: programowy rasteryzator i logika współdzielą zasoby CPU.
- Główna seria 160 prób pochodzi z jednego procesu i jednej sesji
  systemowej. W tle przez krótki czas generowano próbne wykresy i składano
  roboczą wersję dokumentu. Nie izolowano obciążenia systemu. Zachowano
  wszystkie okna i opóźnione klatki; nie filtrowano obserwacji odstających.

## Scenariusz i kontrola obciążenia

1. Na pustym prostokącie nawigacyjnym powstaje 1, 5, 12 lub 25 obiektów
   `fighter.tscn` z jednej drużyny, w maksymalnie pięciu kolumnach. Każdy dostaje
   `HoldOrder` z punktem docelowym 1000 px na prawo od własnej pozycji.
   Aktywne są ruch, omijanie, percepcja, standardowy kontroler AI i grafika
   postaci. Brak przeciwników eliminuje zgony i zmianę liczby agentów.
2. Przy stabilnym rozkazie gra normalnie nie planuje od nowa przy każdym
   `think()`. W tej scenie dodatkowy sensor wywołuje `request_replan()`
   **dopiero wewnątrz** zaplanowanego cyklu, bez zmiany faktów ani
   wcześniejszego budzenia postaci. Planer nadal wybiera cel i wyszukuje
   plan spośród 8 akcji i 7 celów. Scena sprawdza poprawność planu
   `MoveToOrder → HoldStation`, brak trafienia w limit, przeżycie oraz
   przesunięcie każdej postaci o co najmniej 100 px.
3. Dla `offset=0` każdy agent wywołuje `start(0.0)`. Dla `offset=1`
   opóźnienie startu jest losowane jednostajnie z zakresu 0–0,2 s,
   tak jak w domyślnym `GoapAgent.start()`, lecz z osobnego generatora.
   Ziarno obu generatorów (gry i faz) to `420000 + 100 × trial + agents`.
   Rozdzielenie generatorów zapobiega zmianie losowań percepcji w wariancie
   bez przesunięcia. Losowe fazy nie oznaczają idealnie równych odstępów:
   kilka postaci może planować w tym samym takcie.
4. W każdej z 20 rund porównano oba warianty obok siebie dla każdej
   liczebności. W rundach nieparzystych zaczynano od przesunięcia,
   w parzystych od synchronizacji. Kolejność rozmiarów obracano o jedną
   pozycję co rundę. Przed każdą próbą tworzono nowe postacie; po pomiarze
   zatrzymywano ich kontrolery i zwalniano scenę.
5. Pomijano co najmniej 26 taktów rozgrzewki, do najbliższego końca
   renderowania. Dla planera liczono dokładnie 130 kolejnych taktów.
   Przy `think_interval=0.2` i odejmowaniu kroku symulacji aż do wartości
   nie większej od zera zaobserwowano odstęp **13**, a nie 12 taktów.
   Weryfikator sprawdza ten odstęp i pierwszą fazę na podstawie śladu,
   a także 10 planów na agenta i dwa rozwinięte węzły na plan.
   Okno FPS kończy się z pierwszą pełną klatką obejmującą ostatni takt.
   Gdy jedna klatka obejmuje kilka taktów, może zawierać dodatkowy krok
   fizyki. Plany z takich dodatkowych kroków nie wchodzą do statystyk A*.

## Dane oraz definicje miar

- `performance_trace.jsonl`: pierwsza linia zawiera metadane. Kolejne
  linie to próby w kolejności wykonania: wylosowane fazy `phase_us`,
  czasy między kolejnymi końcami renderowania `frame_us`, liczniki
  i zdarzenia `plans` w formacie `[takt, indeks agenta, czas µs, węzły]`.
  Indeksy postaci zaczynają się od zera, takty pomiarowe od jedynki.
- `performance.csv`: jedna próba w wierszu. `mean_planning_ms` to średni
  czas pojedynczego `plan_best`, odczytany przez `Time.get_ticks_usec()`
  bezpośrednio wokół wywołania. Jest to czas upływający na wątku głównym,
  obejmujący także ewentualne wywłaszczenie, nie czas procesora z profilera.
  Nie obejmuje poprzedzających sensorów ani późniejszego wykonania planu.
  `mean_nodes` to średnia z `GoapPlan.nodes_expanded`. `peak_planning_ms`
  to największa **suma** czasów planowania w jednym takcie fizyki.
  `peak_concurrent_plans` oznacza największą liczbę wywołań w jednym takcie,
  nie osobne wątki. `fps` to liczba pełnych klatek podzielona przez czas
  okna w sekundach, a nie średnia odwrotności poszczególnych czasów.
- `performance_summary.csv`: średnie z 20 prób o równych wagach
  (w tym średnia z 20 maksimów obciążenia planera). `min_trial_fps` to
  najmniejsza średnia FPS jednej próby. `pooled_p95_frame_ms` i
  `max_frame_ms` obliczono ze wszystkich interwałów danej grupy, bez
  uśredniania percentyli. P95 to element na pozycji ⌈0,95 × N⌉ po sortowaniu,
  licząc od 1. `over_budget_frames` zlicza wszystkie interwały dłuższe
  niż 1/60 s. Średnia powyżej 60 FPS sama nie dowodzi braku spadków.

## Interpretacja

Zarejestrowano 160 prób, 17 200 wywołań planera oraz 33 733 klatki.
Każdy z poniższych wierszy zestawia dwa warianty. Strzałka oznacza przejście
od wspólnego startu do losowych faz, nie zmianę w kolejnych rundach.

| Agenci | Średni szczyt na takt [ms] | Średni czas wywołania [ms] | Średnia FPS | Klatki ponad 1/60 s |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 0,361 → 0,368 | 0,282 → 0,278 | 135,64 → 137,93 | 0/5879 → 0/5976 |
| 5 | 1,362 → 0,601 | 0,197 → 0,250 | 118,72 → 120,11 | 0/5142 → 0/5201 |
| 12 | 3,472 → 0,806 | 0,215 → 0,259 | 83,50 → 83,87 | 97/3614 → 17/3631 |
| 25 | 6,560 → 1,402 | 0,226 → 0,259 | 50,16 → 48,83 | 1814/2171 → 1900/2119 |

Przy 5, 12 i 25 agentach w każdej z 60 par prób przesunięcie obniżyło
szczytowy łączny czas planowania w takcie. Średnie szczyty zmalały
odpowiednio o 55,9%, 76,8% i 78,6% względem wariantu synchronicznego.
Nie oznacza to szybszego wykonania pojedynczego planu: średni czas wywołania
wzrósł dla tych trzech liczebności. Przy jednym agencie nie ma równoczesnych
wywołań różnych postaci, więc różnica stanowi punkt odniesienia dla
zmienności pomiarów, a nie dowód na korzyść rozłożenia obciążenia.

Dla pięciu agentów wszystkie 10 343 interwały mieściły się w 1/60 s.
Najdłuższe wyniosły 16,590 ms przy wspólnym starcie i 12,478 ms z fazami.
Kryterium WN2/KA4 potwierdzono w tej scenie i na tym stanowisku, nie
dla dowolnej rozgrywki. Dla 12 agentów średnia przekraczała 60 FPS,
ale część klatek przekroczyła budżet. Przy 25 agentach oba warianty
miały średnio mniej niż 60 FPS. Samo rozłożenie cykli nie usuwa kosztu
renderowania ani pozostałych podsystemów gry.

## Osobny profil czasu CPU

Dla wykresów przebiegu wykonano dodatkowy pomiar z włączonymi zegarami CPU,
**nie** wykorzystano czasu ściennego jako przybliżenia czasu procesora.
Przed pomiarem wybrano powtórzenie nr 1 przy 5 i 25 agentach dla obu
wariantów, bez wybierania najkorzystniejszej próby. To odpowiednio ziarna
420105 i 420125. Zachowano ten sam scenariusz, fazy i kolejność wariantów.
W zapisanych czterech próbach każdy agent planował w tych samych taktach
co w odpowiadającej mu próbie pierwotnej. Są to osobne przebiegi,
nie kolejne powtórzenia w tabelach: 520 taktów, 600 planów, 754 klatki.

Skrypt `run.sh KATALOG --profile` generuje interfejs GDExtension z lokalnego Godot
i buduje moduł `cpu_clock.c` w ignorowanym katalogu
`mini-fechter/.godot/performance-cpu/`. Moduł nie wymaga instalacji
w systemie. Ładuje go wyłącznie opcjonalny tryb profilowania. Zapis
`performance_cpu_trace.jsonl` zawiera surowe odczyty zegarów oraz
dane analogiczne do śladu głównego:

- `plan_cpu_ns` odpowiada pozycjom `plans` w tej samej kolejności.
  To różnice `clock_gettime(CLOCK_THREAD_CPUTIME_ID)` na wątku głównym
  wokół pojedynczego wywołania planera, z niewielkim kosztem pomiaru.
  Wewnątrz zmierzono również upływ czasu ściennego. Granice odczytów nie
  są idealnie równoczesne, więc dla krótkich wywołań CPU może nieznacznie
  przekroczyć wewnętrzny pomiar czasu ściennego.
- `tick_wall_us_cpu_ns` przechowuje kolejno początek taktu w mikrosekundach
  zegara monotonicznego i czas CPU w nanosekundach dla grupy aktualizacji
  między priorytetami fizyki −100 i 100. W tym przedziale aktualizują się
  postacie. Jest to **część** kroku fizyki objęta skryptami, w tym planer,
  a nie czas całego silnika ani suma ze wszystkich wątków.
- `frame_process_ns` to narastający czas CPU wszystkich wątków procesu
  Godot (`CLOCK_PROCESS_CPUTIME_ID`) odczytany na granicach `frame_us`.
  Uwzględnia m.in. programowe renderowanie w procesie, nie obejmuje
  odrębnego procesu serwera Xvfb.

W `performance_timeline.csv` każdy wiersz odpowiada jednemu taktowi.
`time_ms` to rzeczywisty początek przetwarzania taktu względem początku
okna, nie numer taktu podzielony przez 60. `planning_ms` (czas ścienny)
i `planning_cpu_ms` (czas CPU) są sumami wywołań planera w takcie.
Takty bez wywołań mają zera. `physics_cpu_ms` już zawiera czas planera,
więc tych wartości nie należy dodawać.

W `performance_process_cpu.csv` łączono kolejne pełne klatki do osiągnięcia
co najmniej 50 ms; końcową resztę krótszą niż 50 ms dołączono do poprzedniego
okna. W ten sposób uzyskano 152 sąsiadujące w obrębie prób przedziały
o długości 50,118–74,181 ms bez pomijania i powielania klatek.
`process_cpu_pct = 100 × ΔCPU / Δt`, gdzie oba czasy są w tej samej jednostce.
100% oznacza jeden w pełni zajęty procesor logiczny. Przedziały obejmujące
kilka taktów nie odwzorowują każdego piku pojedynczego planera.

| Agenci i wariant | Takty z planami / 130 | Szczyt CPU planera [ms/takt] | Suma CPU planera [ms] | Średnie użycie CPU procesu |
| --- | ---: | ---: | ---: | ---: |
| 5, razem | 10 | 1,519 | 11,40 | 186,57% |
| 5, z fazami | 50 | 0,350 | 11,71 | 191,77% |
| 25, razem | 10 | 6,936 | 62,28 | 161,09% |
| 25, z fazami | 110 | 1,231 | 70,41 | 159,49% |

Średnie użycie CPU to stosunek czasu CPU do czasu całej próby, równoważny
średniej ważonej długością okien. W tych dwóch parach przesunięcie
rozłożyło pracę na większą liczbę taktów i zmniejszyło jej maksymalny koszt
w jednym takcie. Nie zmniejszyło łącznego czasu CPU planera. Nie należy
wywodzić z tych pojedynczych profili poprawy wydajności całego procesu.
