# Dobór i adaptacja metodyki

## 1. O projekcie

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

### Ograniczenia projektu

1) **Zespół** - dwie osoby (Yauheni Pyryeu, Matsvei Kasparovich), pracujące w niepełnym wymiarze czasu (ok. 6-8 godzin tygodniowo na osobę), łączące projekt z pracą zawodową i studiami.
2) **Termin** - sztywny harmonogram akademicki z cyklicznymi terminami raportów oraz końcowym terminem oddania projektu (styczeń 2027).
3) **Technologia** - implementacja w silniku Godot, którego zespół dopiero się uczy.
4) **Charakter pracy** - znaczną część projektu stanowią zadania badawcze i dokumentacyjne (przegląd literatury, analiza porównawcza), a nie wyłącznie wytwarzanie kodu.

### Główne etapy projektu

1) Przegląd literatury oraz omówienie zasad działania GOAP, Behavior Trees i Finite State Machines.
2) Analiza porównawcza algorytmów pod kątem struktury, elastyczności, łatwości rozbudowy i zastosowań w grach.
3) Zaprojektowanie systemu GOAP w autorskiej grze 2D.
4) Implementacja systemu GOAP.

## 2. Ocena według modelu uproszczonego - 5 kryteriów

W tej części projekt oceniono według uproszczonego modelu B. Boehma i R. Turnera (*Balancing Agility and Discipline*, Addison-Wesley, 2004) opartego na pięciu kryteriach: rozmiar, krytyczność, dynamika, osoby oraz kultura. Wynik przedstawiono na wykresie radarowym wzorowanym na slajdzie 28 wykładu 7. Im bliżej środka wykresu znajduje się ocena danego kryterium, tym bardziej projekt pasuje do metodyk **zwinnych**; im bliżej brzegu, tym bardziej do metodyk **zdyscyplinowanych (klasycznych)**.

![Ocena projektu według modelu uproszczonego (5 kryteriów)](radar_5_kryteriow.png)

### Rozmiar

W projekcie uczestniczą **2 osoby**. Jest to wartość znajdująca się przy samym środku skali (≤ 3 osoby), co jednoznacznie wskazuje na metodyki zwinne. Mały zespół nie wymaga rozbudowanej koordynacji ani sformalizowanej komunikacji, charakterystycznych dla metodyk zdyscyplinowanych.

**Wniosek: metodyki zwinne.**

### Krytyczność

Projekt ma charakter akademicki i badawczo-edukacyjny. Ewentualna awaria lub błąd w produkcie nie zagraża zdrowiu ani życiu ludzi, nie powoduje też strat finansowych o charakterze krytycznym. Skutki niepowodzenia ograniczają się do utraty komfortu oraz środków uznaniowych (czas zespołu, ocena projektu). Plasuje to projekt blisko środka skali.

**Wniosek: metodyki zwinne.**

### Dynamika

Wymagania projektu wciąż ewoluują - część kryteriów akceptacji jest doprecyzowywana w trakcie realizacji zadań (co odnotowano w retrospektywie sprintu, raport 5), a zakres praktycznej implementacji GOAP zależy od wniosków z trwającej analizy porównawczej oraz od stopnia opanowania silnika Godot. Szacujemy zmienność wymagań na poziomie ok. 30% miesięcznie. Wysoka dynamika sprzyja metodykom zwinnym.

**Wniosek: metodyki zwinne.**

### Osoby

Zespół tworzą studenci posiadający dobrą znajomość narzędzi programistycznych, lecz ograniczone doświadczenie zawodowe oraz brak doświadczenia w silniku Godot i w tworzeniu zasobów graficznych (odnotowane jako ryzyko w raporcie 5). W kategoriach Cockburna przeważają poziomy 1B oraz 0/-1, przy niewielkim udziale osób na poziomie 2 i 3. Metodyki zwinne wymagają stosunkowo wysokiego udziału osób doświadczonych, zdolnych do pracy przy niewielkiej liczbie sformalizowanych procedur. **Jest to jedyne kryterium, które wyraźnie odciąga projekt w stronę metodyk zdyscyplinowanych** - na wykresie ocena tego kryterium wykracza poza obszar metodyk zwinnych.

**Wniosek: kryterium niejednoznaczne, z przewagą w stronę metodyk zdyscyplinowanych.**

### Kultura

Zespół dobrze czuje się w warunkach dużej swobody działania i samodzielności, preferuje elastyczność nad sztywnymi procedurami (orientacja „na chaos” na poziomie ok. 70%). Taka kultura pracy jest typowa dla małych, samoorganizujących się zespołów i sprzyja metodykom zwinnym.

**Wniosek: metodyki zwinne.**

### Podsumowanie oceny uproszczonej

Cztery z pięciu kryteriów (rozmiar, krytyczność, dynamika, kultura) jednoznacznie wskazują na metodyki zwinne, a wieloboki oceny mieszczą się w obszarze metodyk zwinnych. Jedynie kryterium „osoby” wykracza poza ten obszar, sygnalizując realne ryzyko związane z ograniczonym doświadczeniem zespołu. Mimo to ogólny obraz jest spójny: **projekt zdecydowanie lepiej pasuje do metodyk zwinnych.** Niedopasowanie w kryterium „osoby” należy świadomie skompensować w ramach adaptacji metodyki (punkt 5).

## 3. Ocena według zaadaptowanego modelu pełnego - 7 kryteriów

W tej części projekt oceniono według siedmiu wybranych kryteriów rozłożonych na cztery obszary modelu pełnego Boehma i Turnera. Dla każdego kryterium wskazano, do „własnego podwórka” (ang. *home ground*) którego typu metodyk projekt bardziej pasuje.

### 3.1. Zastosowanie

#### Główne cele

Głównym celem projektu jest dostarczenie wartości w postaci analizy porównawczej algorytmów oraz działającego prototypu GOAP, a nie zapewnienie wysokiej niezawodności czy przewidywalności charakterystycznej dla systemów o znaczeniu krytycznym. Projekt nastawiony jest na szybkie dostarczanie efektów i reagowanie na zmiany (np. wnioski z analizy wpływają na kształt implementacji). Odpowiada to podwórku metodyk zwinnych. Pewien element przewidywalności wnosi sztywny harmonogram akademicki, ale nie zmienia on głównego nastawienia projektu.

**Własne podwórko: metodyki zwinne.**

#### Środowisko

Środowisko projektu jest zmienne (turbulentne): zespół uczy się nowego silnika, prowadzi prace eksploracyjne, a wymagania są stopniowo doprecyzowywane. Skala produktu jest niewielka, a prace skoncentrowane na pojedynczym projekcie. Takie warunki odpowiadają metodykom zwinnym.

**Własne podwórko: metodyki zwinne.**

### 3.2. Zarządzanie

#### Komunikacja

Komunikacja w dwuosobowym zespole jest częsta, bezpośrednia i nieformalna - asynchronicznie przez Telegram oraz synchronicznie przez Discord (raport 1). Wiedza jest przekazywana głównie w sposób ukryty (tacit), w bezpośrednich rozmowach, bez potrzeby tworzenia obszernej dokumentacji projektowej na potrzeby wewnętrznej koordynacji. Jest to model komunikacji typowy dla metodyk zwinnych.

**Własne podwórko: metodyki zwinne.**

### 3.3. Techniczne

#### Wymagania

Wymagania są reprezentowane jako priorytetyzowany backlog produktu z elementami w formie zbliżonej do historyjek użytkownika oraz kryteriów akceptacji (raporty 2 i 3). Są one nieformalne i podlegają zmianom, których nie da się w pełni przewidzieć z góry. Odpowiada to podwórku metodyk zwinnych, w odróżnieniu od sformalizowanych, kompletnych specyfikacji wymagań typowych dla metodyk zdyscyplinowanych.

**Własne podwórko: metodyki zwinne.**

#### Wytwarzanie

Wytwarzanie opiera się na prostym projekcie architektury, krótkich przyrostach i założeniu, że refaktoryzacja jest tania (mała baza kodu, prototyp). Nie jest planowany rozbudowany, kompletny projekt architektury z wyprzedzeniem. Takie podejście odpowiada metodykom zwinnym.

**Własne podwórko: metodyki zwinne.**

### 3.4. Osoby

#### Klient

Rolę klienta pełnią opiekun projektu (dr hab. inż. Piotr Mironowicz) oraz - pośrednio - docelowi użytkownicy reprezentowani przez personę Tomka (raport 2). Opiekun nie jest klientem dedykowanym ani współlokowanym: spotkania odbywają się co najmniej raz w miesiącu, a kontakt bieżący prowadzony jest drogą mailową. Metodyki zwinne zakładają stały, dostępny „na miejscu” kontakt z klientem (model CRACK), dlatego **to kryterium odciąga projekt w stronę metodyk zdyscyplinowanych** i stanowi wyraźne niedopasowanie do metodyk zwinnych.

**Własne podwórko: metodyki zdyscyplinowane (niedopasowanie do metodyk zwinnych).**

#### Kultura

Kultura zespołu opiera się na komforcie wynikającym ze swobody i upełnomocnienia (wiele stopni swobody działania), a nie na poczuciu bezpieczeństwa płynącym z jasnych, sztywnych procedur. Jest to kultura typowa dla metodyk zwinnych, spójna z oceną kryterium „kultura” w modelu uproszczonym.

**Własne podwórko: metodyki zwinne.**

### Podsumowanie oceny pełnej

Sześć z siedmiu kryteriów (główne cele, środowisko, komunikacja, wymagania, wytwarzanie, kultura) wskazuje na podwórko metodyk zwinnych. Jedynym wyraźnym niedopasowaniem jest kryterium „klient” - brak dedykowanego, współlokowanego klienta, co jest typowe dla projektów akademickich. Wniosek z modelu pełnego potwierdza zatem wniosek z modelu uproszczonego: **projekt należy do podwórka metodyk zwinnych**, przy świadomym niedopasowaniu w obszarze relacji z klientem (oraz, z modelu uproszczonego, w obszarze doświadczenia zespołu).

## 4. Model dostarczania produktu końcowego projektu

Rozważono trzy modele dostarczania produktu: jednorazowy, przyrostowy oraz ciągły.

* **Model ciągły** zakłada częste, automatyczne wdrażanie kolejnych wersji do użytkownika (np. usługi SaaS). Nie pasuje do projektu - produkt nie jest usługą wdrażaną na bieżąco u odbiorcy.
* **Model jednorazowy** opisuje produkt dostarczany w całości na końcu. Z perspektywy odbiorcy akademickiego (obrona projektu w styczniu 2027) występuje element jednorazowego przekazania końcowego, jednak model ten nie oddaje sposobu, w jaki produkt powstaje.
* **Model przyrostowy** najlepiej opisuje rzeczywisty przebieg prac. Produkt jest budowany i dostarczany w kolejnych, użytecznych przyrostach: dokument porównawczy, prezentacja, projekt systemu GOAP, a następnie jego implementacja. Każdy przyrost stanowi domkniętą wartość, a kolejne bazują na poprzednich.

**Wybrany model: przyrostowy.** Projekt rozwijany jest przyrostowo w ramach kolejnych sprintów, a na samym końcu następuje jednorazowe przekazanie produktu końcowego (obrona). Model przyrostowy w naturalny sposób sugeruje metodykę **zwinną**, opartą na iteracjach i sprintach (np. Scrum).

## 5. Metodyka i jej adaptacja

### Zalecany bazowy typ metodyki

Wszystkie trzy analizy prowadzą do spójnego wniosku:

* model uproszczony (punkt 2) - 4 z 5 kryteriów wskazują na metodyki zwinne;
* model pełny (punkt 3) - 6 z 7 kryteriów wskazuje na podwórko metodyk zwinnych;
* model dostarczania (punkt 4) - model przyrostowy sugeruje metodykę zwinną.

**Zalecanym bazowym typem metodyki są metodyki zwinne.**

### Wybór konkretnej metodyki

Jako konkretną metodykę wybrano **Scrum z elementami Kanban (Scrumban)**. Wybór ten wynika nie tylko z analizy, lecz także z dotychczasowej praktyki zespołu, który stosuje już artefakty i wydarzenia scrumowe: backlog produktu (raport 2), backlog sprintu i planowanie metodą Planning Poker (raport 3), a także retrospektywę sprintu (raport 5). Jednocześnie zespół wprowadził tablicę Kanban z limitami WIP (raport 4), co naturalnie prowadzi do podejścia Scrumban - łączącego sprintowe ramy Scruma z wizualizacją i ograniczaniem przepływu pracy z Kanbana.

### Cechy i elementy projektu niepasujące do wybranej metodyki oraz adaptacja

Zgodnie z istotą zadania poniżej jawnie wskazano elementy projektu, które nie pasują do „czystego” Scruma (w tym wykraczające poza kryteria z punktów 2-4), i dla każdego z nich zaproponowano świadomą modyfikację, rozszerzenie lub przycięcie metodyki wraz z uzasadnieniem, jak kompensuje ono niedopasowanie.

1) **Brak dedykowanego, współlokowanego klienta (kryterium „klient” z punktu 3.4).**
   Scrum zakłada stale dostępnego Właściciela Produktu / klienta. W projekcie opiekun (klient zewnętrzny) jest dostępny zasadniczo raz w miesiącu, a użytkownicy końcowi (niezależni twórcy gier) nie są dostępni bezpośrednio.
   **Adaptacja (rozszerzenie):** jeden członek zespołu (Yauheni Pyryeu, kierownik projektu) pełni rolę zastępczego Właściciela Produktu (proxy PO), reprezentując opiekuna oraz personę użytkownika (Tomek). Kryteria akceptacji wyprowadzane są z persony i backlogu, a następnie walidowane na miesięcznych spotkaniach z opiekunem; pomiędzy spotkaniami obowiązuje kontakt mailowy.
   **Jak kompensuje:** utrzymuje pojedyncze, jednoznaczne źródło decyzji o wymaganiach i wprowadza okresową walidację zewnętrzną, zastępując brakujący stały kontakt z klientem.

2) **Zbyt mały zespół na pełen zestaw ról i wydarzeń Scruma (kryterium „rozmiar” z punktu 2).**
   Scrum przewiduje wyodrębnione role (Właściciel Produktu, Scrum Master, Deweloperzy) i zakłada zespół deweloperski liczący zwykle 3-9 osób. Przy 2 osobach rozdział ról jest niemożliwy.
   **Adaptacja (przycięcie):** role są łączone - obie osoby są deweloperami, a Yauheni dodatkowo przejmuje obowiązki Właściciela Produktu i Scrum Mastera. Rezygnujemy z formalnego rozdziału ról, zachowując same obowiązki (utrzymanie backlogu, dbanie o proces).
   **Jak kompensuje:** zachowuje funkcje istotne dla procesu bez sztucznego mnożenia ról, które przy dwóch osobach generowałyby wyłącznie narzut.

3) **Codzienny Scrum (Daily Scrum) nieadekwatny do pracy w niepełnym wymiarze czasu (ograniczenie projektu).**
   Przy nakładzie ok. 6-8 godzin tygodniowo codzienne spotkania synchronizacyjne nie mają uzasadnienia.
   **Adaptacja (modyfikacja):** Daily Scrum zastąpiono **dwiema krótkimi synchronizacjami w tygodniu** połączonymi z aktualizacją tablicy Trello - jest to bezpośrednio jeden z action items wybranych w retrospektywie (raport 5).
   **Jak kompensuje:** zachowuje cel codziennego Scruma (synchronizacja, wczesne wykrywanie rozbieżności) przy kadencji dopasowanej do rzeczywistego, niepełnego obciążenia pracą.

4) **Długość sprintu i nieregularna dostępność zespołu (ograniczenie projektu).**
   Klasyczne, krótkie sprinty Scruma zakładają zespół pracujący w pełnym wymiarze czasu; tutaj praca jest łączona ze studiami i zatrudnieniem.
   **Adaptacja (modyfikacja):** przyjęto dłuższe, **3-tygodniowe sprinty** z konserwatywną prędkością (21 SP) oraz buforem ok. 20% na zadania niewytwórcze i konsultacje (raport 3).
   **Jak kompensuje:** dłuższy sprint i bufor absorbują nieregularność dostępności, zmniejszając ryzyko niezrealizowania zaplanowanego zakresu.

5) **Tablica Kanban z limitami WIP jako rozszerzenie poza „czysty” Scrum (raport 4).**
   Scrum nie wymaga tablicy z limitami pracy w toku.
   **Adaptacja (rozszerzenie - Scrumban):** na sprintowe ramy Scruma nałożono tablicę Kanban z limitami WIP (m.in. maks. 3 zadania w kolumnach „Doing” i „Code Review”).
   **Jak kompensuje:** wizualizuje przepływ pracy i ogranicza przełączanie kontekstu, co jest szczególnie istotne w bardzo małym zespole o ograniczonym czasie.

6) **Badawczo-dokumentacyjny charakter dużej części prac (ograniczenie projektu).**
   Znaczną część projektu stanowią zadania nieprogramistyczne (przegląd literatury, analiza porównawcza, dokumentacja), które nie pasują do scrumowej definicji przyrostu jako „działającego oprogramowania”.
   **Adaptacja (modyfikacja):** rozszerzono Definicję Ukończenia tak, aby obejmowała również dokumenty i prezentacje (zastosowane już w raportach 2 i 3), a artefakty dokumentacyjne traktowane są jako pełnoprawne elementy backlogu.
   **Jak kompensuje:** zachowuje widoczność, estymowalność i kontrolę jakości prac niewytwórczych w tych samych ramach co prace programistyczne.

7) **Sztywny, przewidujący harmonogram akademicki (kryterium „główne cele” z punktu 3.1).**
   Metodyki zwinne przyjmują zmienność, podczas gdy kalendarz akademicki narzuca stałe terminy raportów oraz termin obrony (styczeń 2027) - cechę metodyk zdyscyplinowanych.
   **Adaptacja (rozszerzenie hybrydowe):** na sprinty nałożono lekki, wysokopoziomowy plan kamieni milowych (plan wydań). Stałe terminy traktowane są jako **stały czas przy zmiennym zakresie**: zakres prototypu gry jest elastyczny i dopasowywany do terminów, natomiast kluczowe produkty (analiza porównawcza i implementacja GOAP) są chronione.
   **Jak kompensuje:** godzi zwinność na poziomie sprintów z przewidywalnością wymaganą przez harmonogram, bez rezygnacji z reagowania na zmiany.

8) **Ograniczone doświadczenie zespołu (kryterium „osoby” z punktu 2).**
   Jest to jedyne kryterium modelu uproszczonego wskazujące na metodyki zdyscyplinowane - metodyki zwinne zakładają wyższy udział osób doświadczonych.
   **Adaptacja (rozszerzenie o praktyki dyscyplinujące):** wprowadzono lekkie praktyki podnoszące jakość i wiedzę zespołu: obowiązkowy przegląd kodu/dokumentu (Pull Request zatwierdzany przez obu członków zespołu, raporty 2 i 3), wewnętrzna i zewnętrzna kontrola jakości (raport 1) oraz świadome rezerwowanie czasu na naukę silnika Godot.
   **Jak kompensuje:** punktowo dodaje dyscyplinę tam, gdzie brak doświadczenia jest największym ryzykiem (jakość, nauka technologii), nie rezygnując z lekkości metodyki zwinnej w pozostałych obszarach.
