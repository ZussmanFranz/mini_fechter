# Wykresy do rozdziałów 6 i 7

Uruchom w katalogu głównym repozytorium. Wymagania: Python 3.10 lub nowszy,
Pycairo (na Arch Linux: `python-cairo`) i lokalny krój Arial rozpoznawany przez
Fontconfig (`fc-match Arial`). Wykresy nie wymagają uruchamiania gry.

```sh
python3 -B -m unittest discover -s documentation/experiments -p 'test_plot_results.py'
python3 -B documentation/experiments/plot_results.py
```

Skrypt czyta `performance.csv`, `performance_timeline.csv`,
`performance_process_cpu.csv`, `battles.csv` i `battles_starts.csv`
z `documentation/experiments/`.
Opcja `--only performance` lub `--only battles` ogranicza wykonanie do jednej
serii. Można wskazać inny katalog wejściowy (`--source KATALOG`) oraz folder
odpowiadający `documentation/` (`--destination KATALOG`). Istniejące pliki
wynikowe są zastępowane dopiero po odczytaniu i narysowaniu wszystkich
wybranych serii. Wejściowe CSV pozostają bez zmian.

Do kontroli bez nadpisywania wyników służy
`python3 -B documentation/experiments/plot_results.py --check`.
Porównanie jest bajtowe: przy zmianie wersji biblioteki Cairo lub pliku czcionki
wygląd może być podobny, a bajty rysunków inne.

Wyniki: `experiments/summary.csv` (23 wiersze z rozdziału 7; kropka dziesiętna)
oraz siedem wykresów w `thesis/images/`: `wykres_wydajnosci`,
`wykres_wydajnosci_no_offset`, `profil_cpu`, `exp_bravery`, `exp_loyalty`,
`exp_sensitivity` i `exp_variance`.
Do pracy należy używać wersji PDF (grafika wektorowa, szerokość 150 mm),
do prezentacji można użyć tych samych rysunków w PNG (2400 px, białe tło).
Po uzupełnieniu tabel w pracy polecenie
`python3 -B documentation/experiments/check_tables.py` porównuje je bezpośrednio
z danymi. Opcja `--print-rows` wypisuje aktualne wiersze LaTeX.

## Interpretacja

- **Planowanie**: 2 warianty przesunięcia × 4 liczby agentów × 20 powtórzeń.
  Kropka reprezentuje jedno okno pomiarowe. Niewielkie rozsunięcie kropek
  w poziomie służy wyłącznie czytelności. Romb przedstawia średnią arytmetyczną
  z 20 okien o równych wagach. W kolejnych wierszach pokazano średni czas
  wywołania planera, maksymalną sumę czasów wywołań w jednym takcie fizyki
  oraz średnią liczbę renderowanych klatek na sekundę. Skale obu rysunków
  są wspólne. Przekroczenie średnio 60 FPS nie wyklucza dłuższych klatek.
- **Profil CPU**: po jednym przebiegu (130 taktów) na wariant dla 5 i 25
  agentów. Oś czasu używa rzeczywistych znaczników, a nie iloczynu numeru
  taktu i stałego kroku symulacji. Pionowe kreski przedstawiają sumę czasu
  CPU wątku przy wywołaniach planera w danym takcie. Linia schodkowa pokazuje
  proces gry wraz z rendererem: 100 × czas CPU wszystkich wątków / czas
  rzeczywisty okna. To inna miara niż maksymalny czas planowania z 20 prób.
  Okna obejmują całe klatki i trwają co najmniej 50 ms; nie pokazują
  pojedynczego skoku krótszego niż okno jako osobnego pomiaru.
- **Odwaga i lojalność**: po 100 starć 6 na 6. W całej serii 305 bitew każda
  banda ma dwóch liderów. Skrypt odrzuca wyniki ze starszego protokołu bez
  sekcji lub z kontrastem 1,8 / 0,2 zamiast 1,5 / 0,5 w pierwszych dwóch
  eksperymentach. Według identyfikatorów `seed` sprawdza też pozycje,
  rozstaw co 42 px, przydział do obu sekcji i jednego kapitana na stronę.
  Mianownik odsetka zwycięstw
  obejmuje także remisy i starcia zakończone limitem czasu. Odcinki przy
  zwycięstwach oznaczają orientacyjne, osobne 95% przedziały Wilsona
  (przybliżenie dwumianowe), nie przedział dla różnicy między bandami.
  Średnia liczba ocalałych dotyczy tylko wygranych. Brak mianownika oznacza
  pustą komórkę CSV i kreskę na rysunku, a nie wartość zero.
- **Miary łączne**: udział planów `Survive` obliczono ze wszystkich wybranych
  planów, a udział czasu w tym celu z sumy osobotaktów żywych wojowników.
  Przeżywalność dotyczy wszystkich liderów, a odległość od lidera jest
  średnią z próbek, w których żyli obaj członkowie pary. W każdym przypadku
  dzielone są sumy liczników i mianowników, nie średnie z udziałów w bitwach.
- **Wrażliwość**: 21 profili po 5 starć. Straty to odsetek poległych,
  pozostałe HP to średni procent początkowej puli zdrowia bandy. Punkty
  zwycięstw są surowymi odsetkami (skok 20 p.p.). Linia dla kroku `k` jest
  średnią z kroków `k−1, k, k+1` (15 starć, tylko `k = 1…19`).
  Sąsiednie okna współdzielą dane; wygładzenie nie zwiększa liczby obserwacji.

## Wariancje z próby na każdym z 21 kroków

Na rysunku `exp_variance` lewa kolumna przedstawia wyniki bandy dynamicznej
(A), a prawa obok każdej miary jej wariancję z próby:
`s² = suma((x − średnia)²) / (n − 1)`. Nie są to przedziały ufności. W CSV
pola z sufiksem `_b` zawierają odpowiednie miary dla drugiej bandy.

| Wynik | Obserwacja użyta do obliczenia wariancji | Pola CSV dla A |
|---|---|---|
| Odsetek zwycięstw | 1 za wygraną, 0 za każdy inny wynik; 5 starć | `win_pct_a`, `win_indicator_var_a` |
| Czas do zwycięstwa | Sekundy tylko w wygranych A, n = `wins_a` | `mean_win_s_a`, `win_time_var_s2_a` |
| Liczba poległych | 6 minus liczba ocalałych, we wszystkich 5 starciach | `mean_losses_a`, `losses_var_a` |

Wariancja wskaźnika wygranej dotyczy wartości 0 i 1, a nie punktów procentowych.
Przy jednej wygranej można podać jej czas, ale nie wariancję czasu. Przy braku
zwycięstw obie komórki są puste. Na wykresie linia nie łączy brakujących
obserwacji. Zakończenie limitem czasu nie jest zwycięstwem, a czas takiego
starcia nie trafia do średniej czasu zwycięstw. Odsetek zwycięstw, szybkość
i straty pokazano oddzielnie, bez nadawania im arbitralnych wag.
