# Wykresy do rozdziałów 6 i 7

Uruchom w katalogu głównym repozytorium. Wymagania: Python 3.10 lub nowszy,
Pycairo (na Arch Linux: `python-cairo`) i lokalny krój Arial rozpoznawany przez
Fontconfig (`fc-match Arial`). Wykresy nie wymagają uruchamiania gry.

```sh
python3 -B -m unittest discover -s documentation/experiments -p 'test_plot_results.py'
python3 -B documentation/experiments/plot_results.py
```

Skrypt czyta `performance.csv` i `battles.csv` z `documentation/experiments/`.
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
oraz pliki `thesis/images/{wykres_wydajnosci,wykres_wydajnosci_no_offset,exp_bravery,exp_loyalty,exp_sensitivity}`.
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
- **Odwaga i lojalność**: po 100 starć 6 na 6. Mianownik odsetka zwycięstw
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
