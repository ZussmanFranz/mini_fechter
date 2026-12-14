%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%                                                                                %
%                              Szablon.cls                                       %
%                                                                                %
% A LaTeX2e document class for Eng/BSc/MSc thesis template                       %
%                                             Gdañsk University of Technology    %
%                                                                                %
%  (c) 2016, by Jakub Maksymiuk                                                  %
%                                                                                %
%  Updated in 2020, by Maciej Dziuban                                            %
%                                                                                %
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

%--------------------------------------------------------------------
% Identification part
%--------------------------------------------------------------------

\def\fileversion{1.0}
\def\filedate{2016/02/01}

\NeedsTeXFormat{LaTeX2e}

\ProvidesClass{Szablon}[\filedate\space Version \fileversion\space by Jakub Maksymiuk]
\typeout{****}
\typeout{*}
\typeout{*  beta version of Szablon - everything may change}
\typeout{*}
\typeout{****}

%--------------------------------------------------------------------
% Declaration of options
%--------------------------------------------------------------------

\newif\ifnostrict

\DeclareOption{strict}{\nostrictfalse }
\DeclareOption{nostrict}{\nostricttrue }
\ProcessOptions \relax

%--------------------------------------------------------------------
% basic class for this one is report class
%--------------------------------------------------------------------

\LoadClass[
  a4paper,
  10pt,
  twoside,
  notitlepage,
]{report}

%--------------------------------------------------------------------
% language - polish by default
%--------------------------------------------------------------------

\RequirePackage{polski}
\RequirePackage[T1]{fontenc}

%--------------------------------------------------------------------
% basic font
%--------------------------------------------------------------------

\usepackage{helvet}
\usepackage{mathpazo}
\renewcommand{\familydefault}{\sfdefault}

%--------------------------------------------------------------------
% baseline
%--------------------------------------------------------------------

\linespread{1.3} % factor 1.3 gives ,,one and a half'' line spacing

%--------------------------------------------------------------------
% margins
%--------------------------------------------------------------------

\RequirePackage[%
    margin=2.5cm,
    a4paper,
    bindingoffset=1cm
]{geometry}

%--------------------------------------------------------------------
% paragraph indentation
%--------------------------------------------------------------------

\usepackage{indentfirst}
\ifnostrict
    \setlength{\parindent}{1.5 em}
\else
    \setlength{\parindent}{1.25cm}
\fi

%--------------------------------------------------------------------
% pagination
%--------------------------------------------------------------------

\pagenumbering{arabic}

\RequirePackage{fancyhdr}

\fancypagestyle{plain}{
  \fancyhf{}
  \fancyfoot[C]{\fontsize{9pt}{9pt}\selectfont\thepage}%
   \renewcommand{\headrulewidth}{0.0pt}
}

\pagestyle{plain}

%--------------------------------------------------------------------
% headings
%--------------------------------------------------------------------
\RequirePackage[explicit, clearempty]{titlesec}

% chapter
\titleformat{\chapter}[hang]
{\bfseries\fontsize{12pt}{24pt}\selectfont}
{\thechapter.\quad}
{0pt}
{\MakeUppercase{#1}}
\titlespacing*{\chapter}{0pt}{12pt}{6pt}

% section
\titleformat{\section}
{\fontsize{11pt}{22pt}\selectfont\bfseries\itshape}
{\thesection.\quad}
{0pt}
{#1}
\titlespacing{\section}{0pt}{12pt}{6pt}

% subsection
\titleformat{\subsection}
{\normalfont\itshape}
{\thesubsection.\quad}
{0pt}
{#1}
\titlespacing{\subsection}{0pt}{12pt}{6pt}

%--------------------------------------------------------------------
% TOC
%--------------------------------------------------------------------

\renewcommand\tableofcontents{%
    \@starttoc{toc}%
}

\RequirePackage{titletoc}

\titlecontents{chapter}
    [0em]
    {}
    {\contentslabel[\thecontentslabel.]{1.5em}}
    {\hspace*{-1.5em}}
    {\dotfill\contentspage}

\titlecontents{section}
    [2em]
    {}
    {\contentslabel[\thecontentslabel.]{2em}}
    {\hspace*{-2.3em}}
    {\dotfill\contentspage}

\titlecontents{subsection}
    [5em]
    {}
    {\contentslabel[\thecontentslabel.]{3em}}
    {\hspace*{-2.3em}}
    {\dotfill\contentspage}

%--------------------------------------------------------------------
% enumerate and itemize
%--------------------------------------------------------------------

\RequirePackage{enumitem}

\setenumerate{
    topsep=1.5\parskip,
    itemsep=1.5\parskip,
    partopsep=10pt,
}
\setenumerate[1]{label=\arabic*.}
\setenumerate[2]{label=\alph*)}

\setitemize{
    itemsep=0pt,
    topsep=0pt,
}

%--------------------------------------------------------------------
% math
%--------------------------------------------------------------------

\RequirePackage{amsmath}
\RequirePackage{amssymb}
\RequirePackage{amsthm}

\newtheoremstyle{SPPG_th1}%
{10pt plus5pt minus2pt}%
{10pt plus3pt}%
{}%
{}%
{\bfseries}%
{.}%
{.5em}%
{}%
\theoremstyle{SPPG_th1}

\newtheorem{definicja}{Definicja}[chapter]
\newtheorem{twierdzenie}[definicja]{Twierdzenie}
\newtheorem{lemat}[definicja]{Lemat}
\newtheorem{fakt}[definicja]{Fakt}
\newtheorem{wniosek}[definicja]{Wniosek}
\newtheorem{przyklad}[definicja]{Przykład}

%--------------------------------------------------------------------
% pictures
%--------------------------------------------------------------------

\RequirePackage{graphicx}
\RequirePackage[font=small,labelfont=bf]{caption}
\RequirePackage{subfig}

% Use Arial font
\usepackage{fontspec}

\setmainfont[
    Path = fonts/,
    BoldFont = arialbd.ttf,
    ItalicFont = ariali.ttf,
    BoldItalicFont = arialbi.ttf
]{arial.ttf}

\setsansfont[
    Path = fonts/,
    BoldFont = arialbd.ttf,
    ItalicFont = ariali.ttf,
    BoldItalicFont = arialbi.ttf
]{arial.ttf}

% Pakiet placeins w trybie bez sztywnego przerywania stron na granicach sekcji
\usepackage[below]{placeins}

% Równania z myślnikiem
\renewcommand{\theequation}{\thechapter-\arabic{equation}}

% Silnik bibliografii
\usepackage[backend=biber, style=numeric, bibstyle=ieee,
           sorting=none, isbn=false, urldate=iso, seconds=true,
           doi=false, url=true]{biblatex}
\addbibresource{bibliography/bibliography.bib}
\renewbibmacro{in:}{}
\renewcommand*{\bibfont}{\small}

% Nazwy wykazów
\renewcommand{\listfigurename}{Wykaz rysunków}
\renewcommand{\listtablename}{Wykaz tabel}
\newcommand{\bibliographyname}{Wykaz literatury}
