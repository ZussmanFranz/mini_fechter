# Scrum: Backlog sprintu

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

## 2. Oszacowanie rozmiaru backlogu produktu

Oszacowanie nakładu pracy potrzebnego na realizację poszczególnych elementów backlogu produktu zostało przeprowadzone za pomocą techniki **Planning Poker**. Ze względu na dwuosobowy skład zespołu, użyto standardowej talii bazującej na ciągu Fibonacciego (1, 2, 3, 5, 8, 13, 20).

W przypadkach, gdy wstępne szacunki członków zespołu różniły się od siebie, przeprowadzano krótką dyskusję mającą na celu ujednolicenie zrozumienia zakresu funkcjonalności (np. czy dany model zachowania wymaga tworzenia niestandardowych animacji), po czym głosowanie było powtarzane aż do osiągnięcia konsensusu. Jednostką estymacji były **Story Points (SP)**.

## 3. Założenia i dobór zakresu sprintu

**Pojemność zespołu (Capacity):**

* Zespół składa się z 2 osób.
* Długość trwania sprintu: 3 tygodnie.
* Zakładany czas pracy na osobę wynosi ok. 6-8 godzin tygodniowo.

**Rezerwa na zadania niewytwórcze (Buffer):**

* Zarezerwowano ok. 20% czasu na spotkania synchronizacyjne, konsultacje z opiekunem (dr hab. inż. Piotr Mironowicz) oraz przygotowanie dokumentacji projektowej na platformę eNauczanie.
* Rzeczywista pojemność zespołu na zadania ze sprintu: **ok. 24 godzin**.

**Prędkość zespołu (Velocity):**

* Z racji tego, że jest to pierwszy sprint rozliczeniowy, przyjęto bardzo bezpieczną prędkość na poziomie **21 Story Points**.

**Wybrane elementy do sprintu:**
Zgodnie z ogólnym harmonogramem (gdzie maj jest przeznaczony na analizę porównawczą algorytmów), do pierwszego sprintu wybrano:

1. **#1** Porównanie 3 najpopularniejszych algorytmów sztucznej inteligencji stosowanych w grach: GOAP, Behaviour Tree oraz Finite State Machine (13 SP).
![Planowanie #1 druga runda](poker_1.png)
2. **#7** Prezentacja porównania 3 najpopularniejszych algorytmów (8 SP).

   Pierwsza runda:
![Planowanie #7](poker_2_1.png)
Druga runda:
![Planowanie #7 druga runda](poker_2_2.png)

**Uzasadnienie wyboru:**
Taki zakres jest optymalny na początek pracy. Skupiamy się na zbudowaniu fundamentów teoretycznych niezbędnych do późniejszego przygotowania projektu implementacji systemu GOAP.

## 4. Cel sprintu

**Cel sprintu:** zbudowanie fundamentów teoretycznych niezbędnych do późniejszego przygotowania projektu implementacji systemu GOAP.

**Wartość dla interesariuszy:** Takie porównanie pomaga interesariuszowi dokonać wyboru algorytmu zachowania postaci dla swojej gry (Zgodnie z pierwszym scenariuszem użycia produktu).

## 5. Backlog sprintu

![Backlog sprintu](backlog.png)

## 6. Kryteria akceptacji

![Kryteria akceptacji #1](criteria_1.png)
![Kryteria akceptacji #7](criteria_7.png)

## 7. Definicja ukończenia

Element backlogu sprintu jest ukończony gdy:

1) Napisano dokument porównawczy bądż stworzono prezentację.
1) Zmiany umieszczono w repozytorium na dedykowanej gałęzi roboczej i utworzono dla nich Pull Request.
1) Dokument został sprawdzony i zatwierdzony przez wszystkich członków zespołu.
1) Po zatwierdzeniu zmian Pull Request został pomyślnie scalony (merge) z główną gałęzią repozytorium.
1) Zaktualizowano stan zadania w backlogu sprintu.
1) W przypadku przentacji wysłano plik .pdf na eNauczanie.
