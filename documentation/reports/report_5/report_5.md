# Scrum: Retrospektywa sprintu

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

## 2. Wybrana technika retrospektywy

Do przeprowadzenia retrospektywy wybrano technikę **Sailboat Retrospective**. Jest to wizualna technika retrospektywy, w której zespół przedstawia zakończony sprint jako rejs łodzi do wybranego celu. Metafora jest prosta: łódź oznacza zespół i projekt, wyspa oznacza cel, wiatr oznacza elementy pomagające w pracy, kotwice oznaczają elementy spowalniające, a skały oznaczają ryzyka, które mogą zagrozić dalszej realizacji projektu.

![Sailboat Retrospective](sailboat_retrospective.jpg)

1) **Wyspa** - cel projektu.
2) **Wiatr** - co pomagało zespołowi w realizacji sprintu.
3) **Kotwice** - co spowalniało lub utrudniało pracę.
4) **Skały** - co może zagrozić kolejnym sprintom.

Technika została wybrana z kilku powodów. Po pierwsze, dobrze pasuje do małego, dwuosobowego zespołu, ponieważ pozwala szybko zebrać najważniejsze obserwacje bez tworzenia rozbudowanych ankiet lub długich formularzy. Po drugie, projekt znajduje się jeszcze na etapie budowania podstaw teoretycznych i przygotowania do implementacji, dlatego ważne jest nie tylko wskazanie problemów z poprzedniego sprintu, lecz także wczesne zauważenie ryzyk przed kolejnymi etapami. Po trzecie, wizualny charakter techniki ułatwia dyskusję.

## 3. Przebieg i wyniki retrospektywy

(przebieg retrospektywy: kiedy i jak się odbyła, kto brał udział, kto moderował, kto notował, ile
trwała, używane narzędzia; bezpośrednie wyniki retrospektywy, wydobyte informacje, sukcesy,
problemy, możliwe rozwiązania itp.; forma prezentacji i omówienia wyników zależna od
zastosowanej techniki lub gry zespołowej)

### 3.1 Informacje organizacyjne

Retrospektywa odbyła się 24.05.2026 na platformie Miro. Brali udział Matsvei i Yauheni, czyli cały zespół. Moderował i notował Yauheni. Używaliśmy systemu notatek Miro.

### 3.2 Przebieg spotkania

Na początku umieściliśmy obraz podstawowy Sailboat Retrospective na Miro, potem zaczęliśmy podczas rozmowy naturalnej definiować obserwacje i umieszczać je na pasujących częściach obrazu jako notatki Miro. Po zdefiniowaniu i rozmieszczeniu obserwacji nastąpił etap definicji i wyboru zadań do wykonania.

### 3.3 Bezpośrednie wyniki retrospektywy

![Retrospective finale](sailboat_done.jpg)

#### Wyspa

Jako główny cel zespół wskazał przygotowanie solidnej podstawy teoretycznej do dalszego projektowania i implementacji systemu GOAP. Oznacza to, że po zakończonym sprincie zespół powinien mieć wystarczająco dobre zrozumienie różnic między GOAP, Behavior Tree oraz Finite State Machine, aby w kolejnych etapach podjąć decyzje projektowe dotyczące implementacji sztucznej inteligencji w grze 2D.

Zespół uznał, że cel sprintu został zasadniczo osiągnięty. Przygotowano prezentację porównawczą oraz pierwszą wersję dokumentu porównawczego, jednak  wymaga on jeszcze sprawdzenia i potwierdzenia.

#### Wiatr

Elementy, które pomagały zespołowi w realizacji sprintu:

1) Dobra znajomość narzędzi programistycznych.
1) Infrastruktura projektu (GitHub, Trello, Miro).
1) Regularna komunikacja.
1) Jasny temat projektu i spójny kierunek (GOAP jako główny algorytm).

#### Kotwice

Elementy, które spowalniały pracę zespołu:

1) Część kryteriów akceptacji trzeba było doprecyzowywać w trakcie robienia zadań.
1) Zbyt ogólne, niedoprecyzowane elementy backlogu.
1) Trello było aktualizowane po zrobieniu pracy, a nie w trakcie.
1) Dokumentacja wymagała dodatkowego formatowania.

#### Skały

Ryzyka, które mogą zagrozić kolejnym sprintom:

1) Realizacja GOAP w silniku Godot może napotkać trudności spowodowane ograniczeniami silnika.
1) Projekt grupowy.
1) Praca.
1) Nauka silnika Godot.
1) Zasoby grafczne są trudne w wykonaniu ze wzgłędu na brak doświadczenia.

## 4. Zadania do wykonania – action items

Po przeprowadzeniu metody selekcji wybraliśmy te 2 zadania do realizacji:

1) **Rozbijać duże elementy backlogu i zatwierdzać wymagania przez cały zespół.** - to zadanie musi doprowadzić do tego, że każdy członek zespołu zrozumie zadanie tak samo. Rozbijanie zadań na mniejsze podzadania również wpłynie na łatwość notowania postępów na Trello w pozytywny sposób.

1) **Wprowadzić dwie krótkie synchronizacje tygodniowo oraz aktualizację Trello podczas spotkania.** - takie synchronizacje mają wyrównać tempo pracy i wykryć ewentualne różnicy w rozumieniu zadań na wcześniejszych etapach.

## 5. Wnioski

Technika Sailboat Retrospective okazała się odpowiednia dla tego projektu i zespołu. Jej największą zaletą była prostota oraz możliwość jednoczesnego spojrzenia na pozytywne elementy sprintu, problemy i przyszłe ryzyka. Dzięki metaforze łodzi dyskusja nie ograniczyła się tylko do pytania, co poszło dobrze lub źle, ale objęła także szerszy kierunek projektu.

Technika była łatwa do wyjaśnienia i zastosowania. Nawet w małym, dwuosobowym zespole pozwoliła uporządkować obserwacje oraz przejść od ogólnych odczuć do konkretnych zadań poprawy. Szczególnie przydatna była kategoria skał, ponieważ pomogła wcześniej zauważyć ryzyka związane z przejściem do projektowania i implementacji systemu GOAP.

Skuteczność techniki można ocenić pozytywnie, ponieważ retrospektywa zakończyła się wyborem konkretnych action items. Zespół nie wybrał zbyt wielu zmian, dzięki czemu istnieje większa szansa, że zostaną one faktycznie wdrożone w kolejnym sprincie.

Satysfakcja uczestników była wysoka. Spotkanie nie było zbyt długie, a forma wizualna ułatwiła rozmowę o problemach bez przypisywania winy konkretnej osobie
