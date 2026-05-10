# Kanban: Tablica Kanban

## 1. O projekcie i produkcie

### Nazwa projektu

Implementacja algorytmu Goal Oriented Action Planning

### Adresowany problem

Porównanie algorytmów sterowania postaci w grach komputerowych.

### Obszar zastosowania

Gry komputerowe.

### Cel i zakres projektu

Celem pracy jest analiza algorytmów sterowania zachowaniem postaci w grach komputerowych, ze szczególnym uwzględnieniem metody Goal Oriented Action Planning (GOAP). Praca obejmuje również porównanie GOAP z dwoma szeroko stosowanymi podejściami: Behavior Tree oraz Finite State Machine, ze wskazaniem ich zalet, ograniczeń i obszarów zastosowań. Dodatkowo w ramach pracy zostanie przygotowany praktyczny przykład implementacji GOAP w prostej grze 2D.

Cele projektu:

1) Przegląd literatury oraz omówienie zasad działania GOAP, Behavior Trees i Finite State Machines.
2) Analiza porównawcza algorytmów pod kątem struktury, elastyczności, łatwości rozbudowy i zastosowań w grach.
3) Zaprojektowanie i implementacja przykładowego systemu GOAP w autorskiej grze 2D.

Szczegółowe aspekty implementacji samej gry autorskiej wykraczają poza zakres projektu, dlatego uwzględnione zostaną wyłącznie elementy bezpośrednio związane z implementacją algorytmu GOAP.

### Główne etapy projektu

1) Przegląd literatury oraz omówienie zasad działania GOAP, Behavior Trees i Finite State Machines.
2) Analiza porównawcza algorytmów pod kątem struktury, elastyczności, łatwości rozbudowy i zastosowań w grach.
3) Zaprojektowanie systemu GOAP w autorskiej grze 2D.
4) Implementacja systemu GOAP.

## 2. Stany zgłoszeń/zadań

Tablica Kanban zawiera następujące kolumny:

1) Backlog - ogólny backlog całego projektu.
1) To DO - backlog sprintu.
1) Doing - zadania wykonywane w tym momencie.
1) Code Review - zadania czekające na sprawdzenie. Mimo tego, że nazwa kolumny zawiera słowo "Code", oznacza ona sprawdzenie poprawności wykonania dowolnego zadania, a nie tylko powązanego z kodem.
1) Done - zadania wykonane.

Diagram przejść między stanami:

![Diagram stanów](diagram_stanow.jpg)

## 3. Limity WIP (Work In Progress)

Dla kolumny "Doing" ustawiono ograniczenie ilości zadań. Za maksymalną liczbę jednoczesnych zadań przyjęliśmy 3 sztuki. Mimo tego, że mamy tylko 2 osoby w zespole, mogą się wydarzyć sytuacje, w których jedna osoba będzie musiała zająć się dwoma zadaniami jednocześnie, i w takim przypadku odkładanie jednego z zadań z powrotem do kolumny "To Do" nie odzwierciedlało by rzeczywistość.

Dla kolumny "Code Review" również ustawiliśmy ograniczenie pozwalające na maksymalnie 3 zadania, czekających na sprawdzenie jednocześnie. Będzie to zmuszało zespół do terminowego sprawdzenia zadań, w związku z czym zmniejszy się ilość kolizji i błędów.

Uwaga, na zrzutach ekranu jest widoczne, że ograniczenie ilości kart dla każdej kolumny jest o 1 wyższe, niż podaliśmy w niniejszym dokumencie. Wynika to z tego, że w systemie Trello ładne nagłówki kolumn są również uznawane za zadania.

## 4. Tablica Kanban

![Kanban](kanban.png)

## 5. Metryki produktywności

Wybraliśmy 2 główne metryki produktywności:

1) Długość realizacji zadań (czas jest mierzony automatycznie po dodaniu zadania do kolumny "Doing").
2) Ilość SP (Story Points) na osobę.

W ramach tego sprintu rozkład SP wygląda następująco:

1) Yauheni Pyryeu - 12 SP.
2) Matsvei Kasparovich - 13 SP.

Niektóre zadania są przypisane do kilku osób jednocześnie, w takim przypadku SP są przyznawane każdej przypisanej osobie.
