-- =============================================================================
--  02_dml.sql  -  Wypozyczalnia ksiazek
--  Dane testowe - realistyczna "migawka" biblioteki
--
--  Ilosci:
--    8  kategorii
--   28  autorow (23 pisarzy + 5 tlumaczy)
--   25  produktow (tytulow)
--   30  powiazan produkt-autor (M:N, w tym 5 z rola 'tlumacz')
--   62  egzemplarzy fizycznych
--   20  klientow
--    4  pracownikow
--   42  wypozyczen  (20 aktywnych + 22 historycznych)
--       -> 15 aktywnych w terminie
--       ->  5 aktywnych przeterminowanych
--       -> 10 historycznych oddanych na czas
--       -> 12 historycznych z rozna historia kary
--   35  platnosci
--    8  rezerwacji
--   25  wpisow w log_audyt (recznie - symulacja triggerow)
--
--  Egzemplarze 'wypozyczony' (20 szt):
--    3,5,6,7,10,13,18,19,22,26,27,33,37,40,49,50,53,55,58,61
--  Egzemplarz 'w naprawie': 14
--  Egzemplarz 'wycofany':   42
--  Pozostale: 'dostepny'
-- =============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK OFF
SET DEFINE OFF

PROMPT
PROMPT =============================================================================
PROMPT  Wypozyczalnia ksiazek - ladowanie danych testowych
PROMPT =============================================================================


-- =============================================================================
--  1. CZYSZCZENIE - usuniecie danych w odwrotnej kolejnosci FK
-- =============================================================================
PROMPT
PROMPT --- Czyszczenie ---

DELETE FROM log_audyt;
DELETE FROM rezerwacje;
DELETE FROM platnosci;
DELETE FROM wypozyczenia;
DELETE FROM egzemplarze;
DELETE FROM produkty_autorzy;
DELETE FROM produkty;
DELETE FROM pracownicy;
DELETE FROM klienci;
DELETE FROM autorzy;
DELETE FROM kategorie;

ALTER SEQUENCE kategorie_seq    RESTART START WITH 1;
ALTER SEQUENCE autorzy_seq      RESTART START WITH 1;
ALTER SEQUENCE klienci_seq      RESTART START WITH 1;
ALTER SEQUENCE pracownicy_seq   RESTART START WITH 1;
ALTER SEQUENCE produkty_seq     RESTART START WITH 1;
ALTER SEQUENCE egzemplarze_seq  RESTART START WITH 1;
ALTER SEQUENCE wypozyczenia_seq RESTART START WITH 1;
ALTER SEQUENCE platnosci_seq    RESTART START WITH 1;
ALTER SEQUENCE rezerwacje_seq   RESTART START WITH 1;
ALTER SEQUENCE log_audyt_seq    RESTART START WITH 1;


-- =============================================================================
--  2. KATEGORIE  (8 gatunkow)
-- =============================================================================
PROMPT --- Kategorie ---

INSERT INTO kategorie VALUES (1, 'Literatura piekna',           'Powiesci i proza wysokoartystyczna');
INSERT INTO kategorie VALUES (2, 'Fantastyka i science fiction', 'Fantasy, SF, literatura spekulatywna');
INSERT INTO kategorie VALUES (3, 'Kryminal i sensacja',          'Powiesci kryminalne, thrillery, sensacja');
INSERT INTO kategorie VALUES (4, 'Literatura faktu',             'Reportaze, eseje, literatura non-fiction');
INSERT INTO kategorie VALUES (5, 'Biografie i wspomnienia',      'Biografie, autobiografie, pamietniki');
INSERT INTO kategorie VALUES (6, 'Historia',                     'Ksiazki historyczne i popularnonaukowe');
INSERT INTO kategorie VALUES (7, 'Poradniki',                    'Rozwoj osobisty, zdrowie, hobby');
INSERT INTO kategorie VALUES (8, 'Ksiazki dla dzieci',           'Literatura dziecieca i mlodziezowa');


-- =============================================================================
--  3. AUTORZY  (28 osob: 23 pisarzy + 5 tlumaczy)
-- =============================================================================
PROMPT --- Autorzy ---

-- pisarze
INSERT INTO autorzy VALUES (1,  'Stanislaw',     'Lem',               'polska',        1921);
INSERT INTO autorzy VALUES (2,  'Andrzej',       'Sapkowski',         'polska',        1948);
INSERT INTO autorzy VALUES (3,  'Boleslaw',      'Prus',              'polska',        1847);
INSERT INTO autorzy VALUES (4,  'Olga',          'Tokarczuk',         'polska',        1962);
INSERT INTO autorzy VALUES (5,  'Zygmunt',       'Miloszewski',       'polska',        1976);
INSERT INTO autorzy VALUES (6,  'Fiodor',        'Dostojewski',       'rosyjska',      1821);
INSERT INTO autorzy VALUES (7,  'George',        'Orwell',            'brytyjska',     1903);
INSERT INTO autorzy VALUES (8,  'J.R.R.',        'Tolkien',           'brytyjska',     1892);
INSERT INTO autorzy VALUES (9,  'Agatha',        'Christie',          'brytyjska',     1890);
INSERT INTO autorzy VALUES (10, 'Yuval Noah',    'Harari',            'izraelska',     1976);
INSERT INTO autorzy VALUES (11, 'Ryszard',       'Kapuscinski',       'polska',        1932);
INSERT INTO autorzy VALUES (12, 'Gabriel',       'Garcia Marquez',    'kolumbijska',   1927);
INSERT INTO autorzy VALUES (13, 'Haruki',        'Murakami',          'japonska',      1949);
INSERT INTO autorzy VALUES (14, 'Antoine de',    'Saint-Exupery',     'francuska',     1900);
INSERT INTO autorzy VALUES (15, 'Astrid',        'Lindgren',          'szwedzka',      1907);
INSERT INTO autorzy VALUES (16, 'Stephen',       'King',              'amerykanska',   1947);
INSERT INTO autorzy VALUES (17, 'Ernest',        'Hemingway',         'amerykanska',   1899);
INSERT INTO autorzy VALUES (18, 'Franz',         'Kafka',             'czeska',        1883);
INSERT INTO autorzy VALUES (19, 'Henryk',        'Sienkiewicz',       'polska',        1846);
INSERT INTO autorzy VALUES (20, 'Joanne K.',     'Rowling',           'brytyjska',     1965);
INSERT INTO autorzy VALUES (21, 'Umberto',       'Eco',               'wloska',        1932);
INSERT INTO autorzy VALUES (22, 'Jozef Ignacy',  'Kraszewski',        'polska',        1812);
INSERT INTO autorzy VALUES (23, 'Jane',          'Austen',            'brytyjska',     1775);
-- tlumacze
INSERT INTO autorzy VALUES (24, 'Anna',          'Przedpelska-Trzeciakowska', 'polska', 1927);
INSERT INTO autorzy VALUES (25, 'Maria',         'Skibniewska',       'polska',        1904);
INSERT INTO autorzy VALUES (26, 'Czeslaw',       'Jastrzebiec-Kozlowski','polska',     1894);
INSERT INTO autorzy VALUES (27, 'Andrzej',       'Polkowski',         'polska',        1953);
INSERT INTO autorzy VALUES (28, 'Bronislaw',     'Zielinski',         'polska',        1922);


-- =============================================================================
--  4. PRODUKTY  (25 tytulow)
--     stawka_dzienna w PLN
-- =============================================================================
PROMPT --- Produkty ---

INSERT INTO produkty VALUES (1,  2, 'Solaris',                           '9788308061824', 1961, 0.80, 'Klasyka polskiej SF - spotkanie z Obcym');
INSERT INTO produkty VALUES (2,  2, 'Wiedzmin: Ostatnie zyczenie',        '9788375780635', 1993, 1.00, 'Zbior opowiadan o wiedzminie Geralcie');
INSERT INTO produkty VALUES (3,  1, 'Lalka',                              '9788373271890', 1890, 0.60, 'Powiesc realistyczna Boleslawa Prusa');
INSERT INTO produkty VALUES (4,  1, 'Ksiegi Jakubowe',                    '9788308063910', 2014, 1.20, 'Powiesc historyczna noblistki Tokarczuk');
INSERT INTO produkty VALUES (5,  3, 'Gniew',                              '9788380974340', 2014, 0.90, 'Kryminal z prokuratorem Szackim');
INSERT INTO produkty VALUES (6,  1, 'Zbrodnia i kara',                    '9788307029331', 1866, 0.70, 'Klasyk literatury rosyjskiej');
INSERT INTO produkty VALUES (7,  2, 'Rok 1984',                           '9788328705487', 1949, 0.85, 'Antyutopia Orwella - Wielki Brat patrzy');
INSERT INTO produkty VALUES (8,  2, 'Hobbit',                             '9788324404971', 1937, 0.95, 'Powiesc fantasy Tolkiena');
INSERT INTO produkty VALUES (9,  3, 'Morderstwo w Orient Expressie',      '9788327148971', 1934, 0.80, 'Kryminal z Herkulesem Poirot');
INSERT INTO produkty VALUES (10, 4, 'Sapiens. Od zwierzat do bogow',      '9788308068397', 2011, 1.10, 'Krotka historia ludzkosci Harariego');
INSERT INTO produkty VALUES (11, 4, 'Cesarz',                             '9788307034201', 1978, 0.65, 'Reportaz Kapuscinskiego o Etiopii');
INSERT INTO produkty VALUES (12, 1, 'Sto lat samotnosci',                 '9788377584434', 1967, 0.90, 'Realizm magiczny - saga rodu Buendia');
INSERT INTO produkty VALUES (13, 1, 'Norwegian Wood',                     '9788377587324', 1987, 0.85, 'Powiesc Murakamiego o milosci i stracie');
INSERT INTO produkty VALUES (14, 8, 'Maly Ksiaze',                        '9788372783912', 1943, 0.50, 'Filozoficzna basn dla dzieci i doroslych');
INSERT INTO produkty VALUES (15, 8, 'Dzieci z Bullerbyn',                 '9788310120458', 1947, 0.50, 'Opowiesc o dziecinstwie na szwedzkiej wsi');
INSERT INTO produkty VALUES (16, 3, 'To',                                 '9788381390491', 1986, 1.00, 'Mroczna powiesc grozy Stephena Kinga');
INSERT INTO produkty VALUES (17, 1, 'Stary czlowiek i morze',             '9788306028139', 1952, 0.70, 'Nowela Hemingwaya - walka z marlinem');
INSERT INTO produkty VALUES (18, 1, 'Proces',                             '9788308052044', 1925, 0.75, 'Absurdystyczna powiesc Kafki');
INSERT INTO produkty VALUES (19, 1, 'Quo Vadis',                          '9788374958578', 1896, 0.65, 'Powiesc Sienkiewicza z czasow Nerona');
INSERT INTO produkty VALUES (20, 8, 'Harry Potter i kamien filozoficzny', '9788380083943', 1997, 1.00, 'Pierwsza czesc sagi o mlodym czarodzieju');
INSERT INTO produkty VALUES (21, 3, 'Imie rozy',                          '9788381396370', 1980, 0.95, 'Historyczny thriller Umberto Eco');
INSERT INTO produkty VALUES (22, 2, 'Wiedzmin: Krew elfow',               '9788375780642', 1994, 1.00, 'Pierwsza czesc sagi wiedzmina');
INSERT INTO produkty VALUES (23, 2, 'Wiedzmin: Czas pogardy',             '9788375780659', 1995, 1.00, 'Druga czesc sagi wiedzmina');
INSERT INTO produkty VALUES (24, 1, 'Stara Basn',                         '9788308004449', 1876, 0.55, 'Powiesciowa kronika piastowska Kraszewskiego');
INSERT INTO produkty VALUES (25, 1, 'Duma i uprzedzenie',                 '9788381390170', 1813, 0.70, 'Romans Jane Austen o uczuciu i konwenansach');


-- =============================================================================
--  5. PRODUKTY_AUTORZY  (30 wierszy - relacja M:N)
--     Ksiazki zagraniczne maja autora + tlumacza
-- =============================================================================
PROMPT --- Produkty-Autorzy (M:N) ---

-- polskie oryginaly (tylko autor)
INSERT INTO produkty_autorzy VALUES (1,  1,  'autor');   -- Solaris / Lem
INSERT INTO produkty_autorzy VALUES (2,  2,  'autor');   -- Wiedzmin Ostatnie / Sapkowski
INSERT INTO produkty_autorzy VALUES (3,  3,  'autor');   -- Lalka / Prus
INSERT INTO produkty_autorzy VALUES (4,  4,  'autor');   -- Ksiegi Jakubowe / Tokarczuk
INSERT INTO produkty_autorzy VALUES (5,  5,  'autor');   -- Gniew / Miloszewski
INSERT INTO produkty_autorzy VALUES (11, 11, 'autor');   -- Cesarz / Kapuscinski
INSERT INTO produkty_autorzy VALUES (19, 19, 'autor');   -- Quo Vadis / Sienkiewicz
INSERT INTO produkty_autorzy VALUES (22, 2,  'autor');   -- Wiedzmin Krew / Sapkowski
INSERT INTO produkty_autorzy VALUES (23, 2,  'autor');   -- Czas Pogardy / Sapkowski
INSERT INTO produkty_autorzy VALUES (24, 22, 'autor');   -- Stara Basn / Kraszewski
-- zagraniczne: autor + tlumacz
INSERT INTO produkty_autorzy VALUES (6,  6,  'autor');   -- Zbrodnia i kara / Dostojewski
INSERT INTO produkty_autorzy VALUES (6,  26, 'tlumacz'); --                  / Jastrzebiec-Kozlowski
INSERT INTO produkty_autorzy VALUES (7,  7,  'autor');   -- Rok 1984 / Orwell (bez tlumacza w danych)
INSERT INTO produkty_autorzy VALUES (8,  8,  'autor');   -- Hobbit / Tolkien
INSERT INTO produkty_autorzy VALUES (8,  25, 'tlumacz'); --         / Skibniewska
INSERT INTO produkty_autorzy VALUES (9,  9,  'autor');   -- Orient Express / Christie
INSERT INTO produkty_autorzy VALUES (9,  24, 'tlumacz'); --                 / Przedpelska-Trzeciakowska
INSERT INTO produkty_autorzy VALUES (10, 10, 'autor');   -- Sapiens / Harari (bez tlumacza)
INSERT INTO produkty_autorzy VALUES (12, 12, 'autor');   -- Sto lat / Garcia Marquez (bez)
INSERT INTO produkty_autorzy VALUES (13, 13, 'autor');   -- Norwegian Wood / Murakami (bez)
INSERT INTO produkty_autorzy VALUES (14, 14, 'autor');   -- Maly Ksiaze / Saint-Exupery (bez)
INSERT INTO produkty_autorzy VALUES (15, 15, 'autor');   -- Dzieci Bullerbyn / Lindgren (bez)
INSERT INTO produkty_autorzy VALUES (16, 16, 'autor');   -- To / King (bez)
INSERT INTO produkty_autorzy VALUES (17, 17, 'autor');   -- Stary czlowiek / Hemingway
INSERT INTO produkty_autorzy VALUES (17, 28, 'tlumacz'); --                  / Zielinski
INSERT INTO produkty_autorzy VALUES (18, 18, 'autor');   -- Proces / Kafka (bez)
INSERT INTO produkty_autorzy VALUES (20, 20, 'autor');   -- Harry Potter / Rowling
INSERT INTO produkty_autorzy VALUES (20, 27, 'tlumacz'); --               / Polkowski
INSERT INTO produkty_autorzy VALUES (21, 21, 'autor');   -- Imie rozy / Eco (bez)
INSERT INTO produkty_autorzy VALUES (25, 23, 'autor');   -- Duma i uprzedzenie / Austen (bez)


-- =============================================================================
--  6. KLIENCI  (20 osob)
-- =============================================================================
PROMPT --- Klienci ---

INSERT INTO klienci VALUES (1,  'Anna',      'Kowalska',     'anna.kowalska@example.com',      '601234567', SYSDATE-400, 'aktywny');
INSERT INTO klienci VALUES (2,  'Piotr',     'Nowak',        'piotr.nowak@example.com',        '602345678', SYSDATE-380, 'aktywny');
INSERT INTO klienci VALUES (3,  'Katarzyna', 'Wisniewska',   'k.wisniewska@example.com',       '603456789', SYSDATE-350, 'aktywny');
INSERT INTO klienci VALUES (4,  'Tomasz',    'Wojcik',       'tomasz.wojcik@example.com',      '604567890', SYSDATE-300, 'aktywny');
INSERT INTO klienci VALUES (5,  'Magdalena', 'Kaminska',     'm.kaminska@example.com',         '605678901', SYSDATE-280, 'aktywny');
INSERT INTO klienci VALUES (6,  'Marcin',    'Lewandowski',  'marcin.lew@example.com',         '606789012', SYSDATE-260, 'aktywny');
INSERT INTO klienci VALUES (7,  'Agnieszka', 'Zielinska',    'a.zielinska@example.com',        '607890123', SYSDATE-240, 'aktywny');
INSERT INTO klienci VALUES (8,  'Krzysztof', 'Szymanski',    'k.szymanski@example.com',        '608901234', SYSDATE-220, 'zawieszony');
INSERT INTO klienci VALUES (9,  'Barbara',   'Wozniak',      'basia.wozniak@example.com',      '609012345', SYSDATE-200, 'aktywny');
INSERT INTO klienci VALUES (10, 'Pawel',     'Dabrowski',    'pawel.dabrowski@example.com',    '600123456', SYSDATE-180, 'aktywny');
INSERT INTO klienci VALUES (11, 'Marta',     'Kubiak',       'marta.kubiak@example.com',       '601122334', SYSDATE-160, 'aktywny');
INSERT INTO klienci VALUES (12, 'Robert',    'Jankowski',    'robert.jankowski@example.com',   '602233445', SYSDATE-140, 'aktywny');
INSERT INTO klienci VALUES (13, 'Joanna',    'Kowalczyk',    'joanna.kowalczyk@example.com',   '603344556', SYSDATE-120, 'aktywny');
INSERT INTO klienci VALUES (14, 'Michal',    'Wieczorek',    'michal.wieczorek@example.com',   '604455667', SYSDATE-100, 'aktywny');
INSERT INTO klienci VALUES (15, 'Aleksandra','Nowak',        'ola.nowak@example.com',          '605566778', SYSDATE-80,  'aktywny');
INSERT INTO klienci VALUES (16, 'Lukasz',    'Malinowski',   'lukasz.malinowski@example.com',  '606677889', SYSDATE-60,  'aktywny');
INSERT INTO klienci VALUES (17, 'Ewa',       'Krawczyk',     'ewa.krawczyk@example.com',       '607788990', SYSDATE-45,  'aktywny');
INSERT INTO klienci VALUES (18, 'Dawid',     'Witek',        'dawid.witek@example.com',        '608899001', SYSDATE-30,  'aktywny');
INSERT INTO klienci VALUES (19, 'Natalia',   'Brzezinska',   'natalia.brzezinska@example.com', '609900112', SYSDATE-20,  'aktywny');
INSERT INTO klienci VALUES (20, 'Slawomir',  'Ostrowski',    'slawomir.ostrowski@example.com', '600011223', SYSDATE-15,  'zablokowany');


-- =============================================================================
--  7. PRACOWNICY  (4 osoby)
-- =============================================================================
PROMPT --- Pracownicy ---

INSERT INTO pracownicy VALUES (1, 'Ewa',    'Mazur',     'Kierownik',            'emazur',     SYSDATE-1000);
INSERT INTO pracownicy VALUES (2, 'Jan',    'Kowalczyk', 'Starszy bibliotekarz', 'jkowalczyk', SYSDATE-700);
INSERT INTO pracownicy VALUES (3, 'Monika', 'Pawlak',    'Bibliotekarz',         'mpawlak',    SYSDATE-400);
INSERT INTO pracownicy VALUES (4, 'Rafal',  'Nowicki',   'Bibliotekarz',         'rnowicki',   SYSDATE-150);


-- =============================================================================
--  8. EGZEMPLARZE  (62 fizyczne sztuki)
--
--  Sygnatura: <PREFIKS>-<nr_produktu_4_cyfry>-<nr_egzemplarza>
--  Prefiksy: SF=Fantastyka, LP=Literatura piekna, KR=Kryminal,
--            LF=Literatura faktu, KD=Ksiazki dla dzieci
--
--  Status 'wypozyczony' na egz: 3,5,6,7,10,13,18,19,22,26,27,33,37,40,49,50,53,55,58,61
--  Status 'w naprawie' na egz: 14
--  Status 'wycofany' na egz:   42
-- =============================================================================
PROMPT --- Egzemplarze ---

-- prod 1: Solaris (3 egz, egz 1-3)
INSERT INTO egzemplarze VALUES (1,  1, 'SF-0001-1', 'dostepny',    'dobry',   SYSDATE-800);
INSERT INTO egzemplarze VALUES (2,  1, 'SF-0001-2', 'dostepny',    'dobry',   SYSDATE-800);
INSERT INTO egzemplarze VALUES (3,  1, 'SF-0001-3', 'wypozyczony', 'zuzyty',  SYSDATE-800);
-- prod 2: Wiedzmin Ostatnie (4 egz, egz 4-7)
INSERT INTO egzemplarze VALUES (4,  2, 'SF-0002-1', 'dostepny',    'dobry',   SYSDATE-750);
INSERT INTO egzemplarze VALUES (5,  2, 'SF-0002-2', 'wypozyczony', 'dobry',   SYSDATE-750);
INSERT INTO egzemplarze VALUES (6,  2, 'SF-0002-3', 'wypozyczony', 'zuzyty',  SYSDATE-600);
INSERT INTO egzemplarze VALUES (7,  2, 'SF-0002-4', 'wypozyczony', 'nowy',    SYSDATE-100);
-- prod 3: Lalka (2 egz, egz 8-9)
INSERT INTO egzemplarze VALUES (8,  3, 'LP-0003-1', 'dostepny',    'zuzyty',  SYSDATE-900);
INSERT INTO egzemplarze VALUES (9,  3, 'LP-0003-2', 'dostepny',    'dobry',   SYSDATE-500);
-- prod 4: Ksiegi Jakubowe (2 egz, egz 10-11)
INSERT INTO egzemplarze VALUES (10, 4, 'LP-0004-1', 'wypozyczony', 'dobry',   SYSDATE-400);
INSERT INTO egzemplarze VALUES (11, 4, 'LP-0004-2', 'dostepny',    'dobry',   SYSDATE-400);
-- prod 5: Gniew (3 egz, egz 12-14)
INSERT INTO egzemplarze VALUES (12, 5, 'KR-0005-1', 'dostepny',    'dobry',   SYSDATE-350);
INSERT INTO egzemplarze VALUES (13, 5, 'KR-0005-2', 'wypozyczony', 'dobry',   SYSDATE-350);
INSERT INTO egzemplarze VALUES (14, 5, 'KR-0005-3', 'w naprawie',  'zniszczony', SYSDATE-350);
-- prod 6: Zbrodnia i kara (2 egz, egz 15-16)
INSERT INTO egzemplarze VALUES (15, 6, 'LP-0006-1', 'dostepny',    'zuzyty',  SYSDATE-850);
INSERT INTO egzemplarze VALUES (16, 6, 'LP-0006-2', 'dostepny',    'dobry',   SYSDATE-300);
-- prod 7: Rok 1984 (4 egz, egz 17-20)
INSERT INTO egzemplarze VALUES (17, 7, 'SF-0007-1', 'dostepny',    'dobry',   SYSDATE-600);
INSERT INTO egzemplarze VALUES (18, 7, 'SF-0007-2', 'wypozyczony', 'dobry',   SYSDATE-600);
INSERT INTO egzemplarze VALUES (19, 7, 'SF-0007-3', 'wypozyczony', 'nowy',    SYSDATE-90);
INSERT INTO egzemplarze VALUES (20, 7, 'SF-0007-4', 'dostepny',    'dobry',   SYSDATE-90);
-- prod 8: Hobbit (3 egz, egz 21-23)
INSERT INTO egzemplarze VALUES (21, 8, 'SF-0008-1', 'dostepny',    'dobry',   SYSDATE-550);
INSERT INTO egzemplarze VALUES (22, 8, 'SF-0008-2', 'wypozyczony', 'dobry',   SYSDATE-550);
INSERT INTO egzemplarze VALUES (23, 8, 'SF-0008-3', 'dostepny',    'dobry',   SYSDATE-200);
-- prod 9: Orient Express (2 egz, egz 24-25)
INSERT INTO egzemplarze VALUES (24, 9, 'KR-0009-1', 'dostepny',    'dobry',   SYSDATE-450);
INSERT INTO egzemplarze VALUES (25, 9, 'KR-0009-2', 'dostepny',    'zuzyty',  SYSDATE-450);
-- prod 10: Sapiens (4 egz, egz 26-29)
INSERT INTO egzemplarze VALUES (26, 10,'LF-0010-1', 'wypozyczony', 'dobry',   SYSDATE-300);
INSERT INTO egzemplarze VALUES (27, 10,'LF-0010-2', 'wypozyczony', 'dobry',   SYSDATE-300);
INSERT INTO egzemplarze VALUES (28, 10,'LF-0010-3', 'dostepny',    'dobry',   SYSDATE-300);
INSERT INTO egzemplarze VALUES (29, 10,'LF-0010-4', 'dostepny',    'nowy',    SYSDATE-80);
-- prod 11: Cesarz (1 egz, egz 30)
INSERT INTO egzemplarze VALUES (30, 11,'LF-0011-1', 'dostepny',    'zuzyty',  SYSDATE-700);
-- prod 12: Sto lat samotnosci (3 egz, egz 31-33)
INSERT INTO egzemplarze VALUES (31, 12,'LP-0012-1', 'dostepny',    'dobry',   SYSDATE-500);
INSERT INTO egzemplarze VALUES (32, 12,'LP-0012-2', 'dostepny',    'dobry',   SYSDATE-500);
INSERT INTO egzemplarze VALUES (33, 12,'LP-0012-3', 'wypozyczony', 'dobry',   SYSDATE-250);
-- prod 13: Norwegian Wood (2 egz, egz 34-35)
INSERT INTO egzemplarze VALUES (34, 13,'LP-0013-1', 'dostepny',    'dobry',   SYSDATE-350);
INSERT INTO egzemplarze VALUES (35, 13,'LP-0013-2', 'dostepny',    'nowy',    SYSDATE-70);
-- prod 14: Maly Ksiaze (2 egz, egz 36-37)
INSERT INTO egzemplarze VALUES (36, 14,'KD-0014-1', 'dostepny',    'dobry',   SYSDATE-600);
INSERT INTO egzemplarze VALUES (37, 14,'KD-0014-2', 'wypozyczony', 'zuzyty',  SYSDATE-600);
-- prod 15: Dzieci z Bullerbyn (2 egz, egz 38-39)
INSERT INTO egzemplarze VALUES (38, 15,'KD-0015-1', 'dostepny',    'dobry',   SYSDATE-500);
INSERT INTO egzemplarze VALUES (39, 15,'KD-0015-2', 'dostepny',    'zuzyty',  SYSDATE-500);
-- prod 16: To (3 egz, egz 40-42)
INSERT INTO egzemplarze VALUES (40, 16,'KR-0016-1', 'wypozyczony', 'dobry',   SYSDATE-400);
INSERT INTO egzemplarze VALUES (41, 16,'KR-0016-2', 'dostepny',    'dobry',   SYSDATE-400);
INSERT INTO egzemplarze VALUES (42, 16,'KR-0016-3', 'wycofany',    'zniszczony', SYSDATE-400);
-- prod 17: Stary czlowiek i morze (2 egz, egz 43-44)
INSERT INTO egzemplarze VALUES (43, 17,'LP-0017-1', 'dostepny',    'dobry',   SYSDATE-450);
INSERT INTO egzemplarze VALUES (44, 17,'LP-0017-2', 'dostepny',    'dobry',   SYSDATE-250);
-- prod 18: Proces (2 egz, egz 45-46)
INSERT INTO egzemplarze VALUES (45, 18,'LP-0018-1', 'dostepny',    'zuzyty',  SYSDATE-700);
INSERT INTO egzemplarze VALUES (46, 18,'LP-0018-2', 'dostepny',    'dobry',   SYSDATE-200);
-- prod 19: Quo Vadis (2 egz, egz 47-48)
INSERT INTO egzemplarze VALUES (47, 19,'LP-0019-1', 'dostepny',    'zuzyty',  SYSDATE-800);
INSERT INTO egzemplarze VALUES (48, 19,'LP-0019-2', 'dostepny',    'dobry',   SYSDATE-400);
-- prod 20: Harry Potter (4 egz, egz 49-52)
INSERT INTO egzemplarze VALUES (49, 20,'KD-0020-1', 'wypozyczony', 'dobry',   SYSDATE-300);
INSERT INTO egzemplarze VALUES (50, 20,'KD-0020-2', 'wypozyczony', 'dobry',   SYSDATE-300);
INSERT INTO egzemplarze VALUES (51, 20,'KD-0020-3', 'dostepny',    'zuzyty',  SYSDATE-300);
INSERT INTO egzemplarze VALUES (52, 20,'KD-0020-4', 'dostepny',    'nowy',    SYSDATE-60);
-- prod 21: Imie rozy (2 egz, egz 53-54)
INSERT INTO egzemplarze VALUES (53, 21,'KR-0021-1', 'wypozyczony', 'dobry',   SYSDATE-350);
INSERT INTO egzemplarze VALUES (54, 21,'KR-0021-2', 'dostepny',    'dobry',   SYSDATE-350);
-- prod 22: Wiedzmin Krew elfow (3 egz, egz 55-57)
INSERT INTO egzemplarze VALUES (55, 22,'SF-0022-1', 'wypozyczony', 'dobry',   SYSDATE-400);
INSERT INTO egzemplarze VALUES (56, 22,'SF-0022-2', 'dostepny',    'dobry',   SYSDATE-400);
INSERT INTO egzemplarze VALUES (57, 22,'SF-0022-3', 'dostepny',    'zuzyty',  SYSDATE-400);
-- prod 23: Czas Pogardy (2 egz, egz 58-59)
INSERT INTO egzemplarze VALUES (58, 23,'SF-0023-1', 'wypozyczony', 'dobry',   SYSDATE-300);
INSERT INTO egzemplarze VALUES (59, 23,'SF-0023-2', 'dostepny',    'dobry',   SYSDATE-300);
-- prod 24: Stara Basn (1 egz, egz 60)
INSERT INTO egzemplarze VALUES (60, 24,'LP-0024-1', 'dostepny',    'zuzyty',  SYSDATE-600);
-- prod 25: Duma i uprzedzenie (2 egz, egz 61-62)
INSERT INTO egzemplarze VALUES (61, 25,'LP-0025-1', 'wypozyczony', 'dobry',   SYSDATE-300);
INSERT INTO egzemplarze VALUES (62, 25,'LP-0025-2', 'dostepny',    'dobry',   SYSDATE-120);


-- =============================================================================
--  9. WYPOZYCZENIA  (42 wiersze)
--
--  Grupy:
--    C) aktywne w terminie     (wyp  1-15, data_zwrotu NULL, termin > SYSDATE)
--    D) aktywne przeterminowane (wyp 16-20, data_zwrotu NULL, termin < SYSDATE)
--    A) historyczne na czas    (wyp 21-30)
--    B) historyczne z kara     (wyp 31-42)
-- =============================================================================
PROMPT --- Wypozyczenia ---

-- ===  C) AKTYWNE W TERMINIE  ===
INSERT INTO wypozyczenia VALUES (1,  1,  3,  3, SYSDATE-5,   SYSDATE+9,  NULL);
INSERT INTO wypozyczenia VALUES (2,  2,  5,  3, SYSDATE-3,   SYSDATE+11, NULL);
INSERT INTO wypozyczenia VALUES (3,  11, 7,  2, SYSDATE-1,   SYSDATE+13, NULL);
INSERT INTO wypozyczenia VALUES (4,  3,  10, 3, SYSDATE-4,   SYSDATE+10, NULL);
INSERT INTO wypozyczenia VALUES (5,  5,  18, 3, SYSDATE-7,   SYSDATE+7,  NULL);
INSERT INTO wypozyczenia VALUES (6,  12, 19, 2, SYSDATE-2,   SYSDATE+12, NULL);
INSERT INTO wypozyczenia VALUES (7,  6,  22, 4, SYSDATE-6,   SYSDATE+8,  NULL);
INSERT INTO wypozyczenia VALUES (8,  13, 26, 3, SYSDATE-1,   SYSDATE+13, NULL);
INSERT INTO wypozyczenia VALUES (9,  9,  27, 2, SYSDATE-8,   SYSDATE+6,  NULL);
INSERT INTO wypozyczenia VALUES (10, 14, 33, 4, SYSDATE-3,   SYSDATE+11, NULL);
INSERT INTO wypozyczenia VALUES (11, 15, 40, 3, SYSDATE-5,   SYSDATE+9,  NULL);
INSERT INTO wypozyczenia VALUES (12, 7,  49, 2, SYSDATE-2,   SYSDATE+12, NULL);
INSERT INTO wypozyczenia VALUES (13, 16, 50, 3, SYSDATE-4,   SYSDATE+10, NULL);
INSERT INTO wypozyczenia VALUES (14, 17, 55, 4, SYSDATE-1,   SYSDATE+13, NULL);
INSERT INTO wypozyczenia VALUES (15, 18, 58, 2, SYSDATE-6,   SYSDATE+8,  NULL);

-- ===  D) AKTYWNE PRZETERMINOWANE  ===
-- klient 4, Wiedzmin egz6, 7 dni po terminie
INSERT INTO wypozyczenia VALUES (16, 4,  6,  3, SYSDATE-21,  SYSDATE-7,  NULL);
-- klient 8 (zawieszony), Gniew egz13, 14 dni po terminie
INSERT INTO wypozyczenia VALUES (17, 8,  13, 2, SYSDATE-28,  SYSDATE-14, NULL);
-- klient 19, Maly Ksiaze egz37, 6 dni po terminie
INSERT INTO wypozyczenia VALUES (18, 19, 37, 3, SYSDATE-20,  SYSDATE-6,  NULL);
-- klient 20 (zablokowany), Imie rozy egz53, 21 dni po terminie
INSERT INTO wypozyczenia VALUES (19, 20, 53, 4, SYSDATE-35,  SYSDATE-21, NULL);
-- klient 10, Duma egz61, 4 dni po terminie
INSERT INTO wypozyczenia VALUES (20, 10, 61, 2, SYSDATE-18,  SYSDATE-4,  NULL);

-- ===  A) HISTORYCZNE - ODDANE NA CZAS  ===
INSERT INTO wypozyczenia VALUES (21, 1,  1,  3, SYSDATE-60,  SYSDATE-46, SYSDATE-48);
INSERT INTO wypozyczenia VALUES (22, 2,  2,  3, SYSDATE-55,  SYSDATE-41, SYSDATE-43);
INSERT INTO wypozyczenia VALUES (23, 3,  8,  2, SYSDATE-50,  SYSDATE-36, SYSDATE-38);
INSERT INTO wypozyczenia VALUES (24, 4,  15, 3, SYSDATE-45,  SYSDATE-31, SYSDATE-32);
INSERT INTO wypozyczenia VALUES (25, 5,  17, 2, SYSDATE-40,  SYSDATE-26, SYSDATE-28);
INSERT INTO wypozyczenia VALUES (26, 6,  21, 3, SYSDATE-35,  SYSDATE-21, SYSDATE-22);
INSERT INTO wypozyczenia VALUES (27, 1,  25, 4, SYSDATE-70,  SYSDATE-56, SYSDATE-56);
INSERT INTO wypozyczenia VALUES (28, 9,  30, 2, SYSDATE-65,  SYSDATE-51, SYSDATE-53);
INSERT INTO wypozyczenia VALUES (29, 10, 31, 3, SYSDATE-60,  SYSDATE-46, SYSDATE-47);
INSERT INTO wypozyczenia VALUES (30, 11, 34, 2, SYSDATE-50,  SYSDATE-36, SYSDATE-36);

-- ===  B) HISTORYCZNE Z KARA  ===
-- klient 7, Orient Express egz24, 1 dzien po terminie
INSERT INTO wypozyczenia VALUES (31, 7,  24, 2, SYSDATE-30,  SYSDATE-16, SYSDATE-15);
-- klient 8, Sapiens egz28, 3 dni po terminie
INSERT INTO wypozyczenia VALUES (32, 8,  28, 3, SYSDATE-80,  SYSDATE-66, SYSDATE-63);
-- klient 12, Maly Ksiaze egz36, 1 dzien po terminie
INSERT INTO wypozyczenia VALUES (33, 12, 36, 3, SYSDATE-40,  SYSDATE-26, SYSDATE-25);
-- klient 13, To egz41, 3 dni po terminie
INSERT INTO wypozyczenia VALUES (34, 13, 41, 4, SYSDATE-55,  SYSDATE-41, SYSDATE-38);
-- klient 14, Stary czlowiek egz43, na czas
INSERT INTO wypozyczenia VALUES (35, 14, 43, 2, SYSDATE-45,  SYSDATE-31, SYSDATE-31);
-- klient 15, Stary czlowiek egz44, 3 dni po terminie
INSERT INTO wypozyczenia VALUES (36, 15, 44, 3, SYSDATE-35,  SYSDATE-21, SYSDATE-18);
-- klient 16, Proces egz45, 6 dni po terminie
INSERT INTO wypozyczenia VALUES (37, 16, 45, 2, SYSDATE-90,  SYSDATE-76, SYSDATE-70);
-- klient 17, Proces egz46, 4 dni po terminie
INSERT INTO wypozyczenia VALUES (38, 17, 46, 3, SYSDATE-30,  SYSDATE-16, SYSDATE-12);
-- klient 3, Quo Vadis egz47, na czas
INSERT INTO wypozyczenia VALUES (39, 3,  47, 4, SYSDATE-100, SYSDATE-86, SYSDATE-85);
-- klient 18, HP egz51, 1 dzien po terminie
INSERT INTO wypozyczenia VALUES (40, 18, 51, 2, SYSDATE-25,  SYSDATE-11, SYSDATE-10);
-- klient 19, WiedzminKrew egz56, na czas
INSERT INTO wypozyczenia VALUES (41, 19, 56, 3, SYSDATE-60,  SYSDATE-46, SYSDATE-44);
-- klient 20, CzasPogardy egz57, 1 dzien po terminie
INSERT INTO wypozyczenia VALUES (42, 20, 57, 4, SYSDATE-40,  SYSDATE-26, SYSDATE-25);


-- =============================================================================
--  10. PLATNOSCI  (35 wierszy)
--
--   Oplata = stawka_dzienna * liczba_dni_rzeczywistych
--   Kara   = dni_zwloki * 0.50 PLN
-- =============================================================================
PROMPT --- Platnosci ---

-- wyp 21 (Solaris 0.80, 12 dni): 12*0.80 = 9.60
INSERT INTO platnosci VALUES (1,  21, 9.60,  'oplata', SYSDATE-48, 'T');
-- wyp 22 (Solaris 0.80, 12 dni): 9.60
INSERT INTO platnosci VALUES (2,  22, 9.60,  'oplata', SYSDATE-43, 'T');
-- wyp 23 (Lalka 0.60, 12 dni): 7.20
INSERT INTO platnosci VALUES (3,  23, 7.20,  'oplata', SYSDATE-38, 'T');
-- wyp 24 (Zbrodnia 0.70, 13 dni): 9.10
INSERT INTO platnosci VALUES (4,  24, 9.10,  'oplata', SYSDATE-32, 'T');
-- wyp 25 (Rok1984 0.85, 12 dni): 10.20
INSERT INTO platnosci VALUES (5,  25, 10.20, 'oplata', SYSDATE-28, 'T');
-- wyp 26 (Hobbit 0.95, 13 dni): 12.35
INSERT INTO platnosci VALUES (6,  26, 12.35, 'oplata', SYSDATE-22, 'T');
-- wyp 27 (Orient 0.80, 14 dni): 11.20
INSERT INTO platnosci VALUES (7,  27, 11.20, 'oplata', SYSDATE-56, 'T');
-- wyp 28 (Cesarz 0.65, 12 dni): 7.80
INSERT INTO platnosci VALUES (8,  28, 7.80,  'oplata', SYSDATE-53, 'T');
-- wyp 29 (Sto lat 0.90, 13 dni): 11.70
INSERT INTO platnosci VALUES (9,  29, 11.70, 'oplata', SYSDATE-47, 'T');
-- wyp 30 (Norwegian 0.85, 14 dni): 11.90
INSERT INTO platnosci VALUES (10, 30, 11.90, 'oplata', SYSDATE-36, 'T');
-- wyp 31 (Orient 0.80, 15 dni): 12.00 + kara 1*0.50
INSERT INTO platnosci VALUES (11, 31, 12.00, 'oplata', SYSDATE-15, 'T');
INSERT INTO platnosci VALUES (12, 31, 0.50,  'kara',   SYSDATE-15, 'T');
-- wyp 32 (Sapiens 1.10, 17 dni): 18.70 + kara 3*0.50 (nie zaplacona!)
INSERT INTO platnosci VALUES (13, 32, 18.70, 'oplata', SYSDATE-63, 'T');
INSERT INTO platnosci VALUES (14, 32, 1.50,  'kara',   SYSDATE-63, 'N');
-- wyp 33 (MalyKsiaze 0.50, 15 dni): 7.50 + kara 1*0.50
INSERT INTO platnosci VALUES (15, 33, 7.50,  'oplata', SYSDATE-25, 'T');
INSERT INTO platnosci VALUES (16, 33, 0.50,  'kara',   SYSDATE-25, 'T');
-- wyp 34 (To 1.00, 17 dni): 17.00 + kara 3*0.50 (nie zaplacona)
INSERT INTO platnosci VALUES (17, 34, 17.00, 'oplata', SYSDATE-38, 'T');
INSERT INTO platnosci VALUES (18, 34, 1.50,  'kara',   SYSDATE-38, 'N');
-- wyp 35 (Stary 0.70, 14 dni): 9.80
INSERT INTO platnosci VALUES (19, 35, 9.80,  'oplata', SYSDATE-31, 'T');
-- wyp 36 (Stary 0.70, 17 dni): 11.90 + kara 3*0.50 (nie zaplacona)
INSERT INTO platnosci VALUES (20, 36, 11.90, 'oplata', SYSDATE-18, 'T');
INSERT INTO platnosci VALUES (21, 36, 1.50,  'kara',   SYSDATE-18, 'N');
-- wyp 37 (Proces 0.75, 20 dni): 15.00 + kara 6*0.50
INSERT INTO platnosci VALUES (22, 37, 15.00, 'oplata', SYSDATE-70, 'T');
INSERT INTO platnosci VALUES (23, 37, 3.00,  'kara',   SYSDATE-70, 'T');
-- wyp 38 (Proces 0.75, 18 dni): 13.50 + kara 4*0.50
INSERT INTO platnosci VALUES (24, 38, 13.50, 'oplata', SYSDATE-12, 'T');
INSERT INTO platnosci VALUES (25, 38, 2.00,  'kara',   SYSDATE-12, 'T');
-- wyp 39 (QuoVadis 0.65, 15 dni): 9.75
INSERT INTO platnosci VALUES (26, 39, 9.75,  'oplata', SYSDATE-85, 'T');
-- wyp 40 (HP 1.00, 15 dni): 15.00 + kara 1*0.50
INSERT INTO platnosci VALUES (27, 40, 15.00, 'oplata', SYSDATE-10, 'T');
INSERT INTO platnosci VALUES (28, 40, 0.50,  'kara',   SYSDATE-10, 'T');
-- wyp 41 (WiedzminKrew 1.00, 16 dni): 16.00
INSERT INTO platnosci VALUES (29, 41, 16.00, 'oplata', SYSDATE-44, 'T');
-- wyp 42 (CzasPogardy 1.00, 15 dni): 15.00 + kara 1*0.50 (nie zaplacona)
INSERT INTO platnosci VALUES (30, 42, 15.00, 'oplata', SYSDATE-25, 'T');
INSERT INTO platnosci VALUES (31, 42, 0.50,  'kara',   SYSDATE-25, 'N');
-- platnosci za aktywne przeterminowane (uplata pobrana przy wypozyczeniu)
INSERT INTO platnosci VALUES (32, 16, 14.00, 'oplata', SYSDATE-21, 'T'); -- Wiedzmin 14 dni*1.00
INSERT INTO platnosci VALUES (33, 17, 12.60, 'oplata', SYSDATE-28, 'T'); -- Gniew 14 dni*0.90
INSERT INTO platnosci VALUES (34, 19, 13.30, 'oplata', SYSDATE-35, 'T'); -- Imie rozy 14 dni*0.95
INSERT INTO platnosci VALUES (35, 20, 9.80,  'oplata', SYSDATE-18, 'T'); -- Duma 14 dni*0.70


-- =============================================================================
--  11. REZERWACJE  (8 wierszy)
-- =============================================================================
PROMPT --- Rezerwacje ---

INSERT INTO rezerwacje VALUES (1, 5,  2,  SYSDATE-6,  'oczekujaca');   -- Wiedzmin
INSERT INTO rezerwacje VALUES (2, 2,  10, SYSDATE-4,  'oczekujaca');   -- Sapiens
INSERT INTO rezerwacje VALUES (3, 3,  4,  SYSDATE-20, 'zrealizowana'); -- Ksiegi Jakubowe (zrealizowana)
INSERT INTO rezerwacje VALUES (4, 11, 16, SYSDATE-3,  'oczekujaca');   -- To
INSERT INTO rezerwacje VALUES (5, 4,  21, SYSDATE-5,  'oczekujaca');   -- Imie rozy (wyp 19 przeterminowane)
INSERT INTO rezerwacje VALUES (6, 14, 20, SYSDATE-2,  'oczekujaca');   -- Harry Potter
INSERT INTO rezerwacje VALUES (7, 9,  4,  SYSDATE-8,  'oczekujaca');   -- Ksiegi Jakubowe (kolejna rez)
INSERT INTO rezerwacje VALUES (8, 1,  7,  SYSDATE-15, 'anulowana');    -- Rok 1984 (anulowana)


-- =============================================================================
--  12. LOG_AUDYT  (25 wierszy)
--  Recznie wstawione wpisy symulujace to, co triggery beda pisac automatycznie.
--  Pokazuje format i rodzaje zdarzen, ktore trigger bedzie rejestrowac.
-- =============================================================================
PROMPT --- Log audyt ---

-- zmiany statusow egzemplarzy przy wypozyczeniu (INSERT wypozyczenia -> UPDATE egzemplarza)
INSERT INTO log_audyt VALUES (1,  'EGZEMPLARZE', 5,  'UPDATE', 'dostepny',    'wypozyczony', SYSDATE-3,   'mpawlak');
INSERT INTO log_audyt VALUES (2,  'EGZEMPLARZE', 7,  'UPDATE', 'dostepny',    'wypozyczony', SYSDATE-1,   'jkowalczyk');
INSERT INTO log_audyt VALUES (3,  'EGZEMPLARZE', 10, 'UPDATE', 'dostepny',    'wypozyczony', SYSDATE-4,   'mpawlak');
INSERT INTO log_audyt VALUES (4,  'EGZEMPLARZE', 18, 'UPDATE', 'dostepny',    'wypozyczony', SYSDATE-7,   'mpawlak');
INSERT INTO log_audyt VALUES (5,  'EGZEMPLARZE', 22, 'UPDATE', 'dostepny',    'wypozyczony', SYSDATE-6,   'rnowicki');
INSERT INTO log_audyt VALUES (6,  'EGZEMPLARZE', 26, 'UPDATE', 'dostepny',    'wypozyczony', SYSDATE-1,   'mpawlak');
INSERT INTO log_audyt VALUES (7,  'EGZEMPLARZE', 55, 'UPDATE', 'dostepny',    'wypozyczony', SYSDATE-1,   'rnowicki');
-- zmiany statusow egzemplarzy przy zwrocie
INSERT INTO log_audyt VALUES (8,  'EGZEMPLARZE', 1,  'UPDATE', 'wypozyczony', 'dostepny',    SYSDATE-48,  'mpawlak');
INSERT INTO log_audyt VALUES (9,  'EGZEMPLARZE', 2,  'UPDATE', 'wypozyczony', 'dostepny',    SYSDATE-43,  'mpawlak');
INSERT INTO log_audyt VALUES (10, 'EGZEMPLARZE', 8,  'UPDATE', 'wypozyczony', 'dostepny',    SYSDATE-38,  'jkowalczyk');
INSERT INTO log_audyt VALUES (11, 'EGZEMPLARZE', 15, 'UPDATE', 'wypozyczony', 'dostepny',    SYSDATE-32,  'mpawlak');
INSERT INTO log_audyt VALUES (12, 'EGZEMPLARZE', 17, 'UPDATE', 'wypozyczony', 'dostepny',    SYSDATE-28,  'jkowalczyk');
INSERT INTO log_audyt VALUES (13, 'EGZEMPLARZE', 24, 'UPDATE', 'wypozyczony', 'dostepny',    SYSDATE-15,  'jkowalczyk');
INSERT INTO log_audyt VALUES (14, 'EGZEMPLARZE', 36, 'UPDATE', 'wypozyczony', 'dostepny',    SYSDATE-25,  'mpawlak');
-- zmiany specjalnych statusow egzemplarzy
INSERT INTO log_audyt VALUES (15, 'EGZEMPLARZE', 14, 'UPDATE', 'dostepny',    'w naprawie',  SYSDATE-30,  'emazur');
INSERT INTO log_audyt VALUES (16, 'EGZEMPLARZE', 42, 'UPDATE', 'dostepny',    'wycofany',    SYSDATE-20,  'emazur');
-- zmiany statusow klientow
INSERT INTO log_audyt VALUES (17, 'KLIENCI',     8,  'UPDATE', 'aktywny',     'zawieszony',  SYSDATE-10,  'emazur');
INSERT INTO log_audyt VALUES (18, 'KLIENCI',     20, 'UPDATE', 'aktywny',     'zablokowany', SYSDATE-14,  'emazur');
-- nowe rezerwacje i ich zmiany
INSERT INTO log_audyt VALUES (19, 'REZERWACJE',  1,  'INSERT', NULL,          'oczekujaca',  SYSDATE-6,   'mpawlak');
INSERT INTO log_audyt VALUES (20, 'REZERWACJE',  2,  'INSERT', NULL,          'oczekujaca',  SYSDATE-4,   'mpawlak');
INSERT INTO log_audyt VALUES (21, 'REZERWACJE',  3,  'UPDATE', 'oczekujaca',  'zrealizowana',SYSDATE-16,  'jkowalczyk');
INSERT INTO log_audyt VALUES (22, 'REZERWACJE',  8,  'UPDATE', 'oczekujaca',  'anulowana',   SYSDATE-14,  'mpawlak');
-- zwroty z kara (UPDATE daty zwrotu w wypozyczeniach)
INSERT INTO log_audyt VALUES (23, 'WYPOZYCZENIA',31, 'UPDATE', NULL,          NULL,          SYSDATE-15,  'jkowalczyk');
INSERT INTO log_audyt VALUES (24, 'WYPOZYCZENIA',37, 'UPDATE', NULL,          NULL,          SYSDATE-70,  'jkowalczyk');
INSERT INTO log_audyt VALUES (25, 'WYPOZYCZENIA',38, 'UPDATE', NULL,          NULL,          SYSDATE-12,  'mpawlak');


-- =============================================================================
--  13. RESTART SEKWENCJI  (nowe ID od 100)
-- =============================================================================
PROMPT
PROMPT --- Restart sekwencji (od 100) ---

ALTER SEQUENCE kategorie_seq    RESTART START WITH 100;
ALTER SEQUENCE autorzy_seq      RESTART START WITH 100;
ALTER SEQUENCE klienci_seq      RESTART START WITH 100;
ALTER SEQUENCE pracownicy_seq   RESTART START WITH 100;
ALTER SEQUENCE produkty_seq     RESTART START WITH 100;
ALTER SEQUENCE egzemplarze_seq  RESTART START WITH 100;
ALTER SEQUENCE wypozyczenia_seq RESTART START WITH 100;
ALTER SEQUENCE platnosci_seq    RESTART START WITH 100;
ALTER SEQUENCE rezerwacje_seq   RESTART START WITH 100;
ALTER SEQUENCE log_audyt_seq    RESTART START WITH 100;


-- =============================================================================
--  14. ZATWIERDZENIE
-- =============================================================================
COMMIT;

SET FEEDBACK ON

PROMPT
PROMPT =============================================================================
PROMPT  Dane testowe zaladowane pomyslnie.
PROMPT =============================================================================

SELECT 'kategorie'        AS tabela, COUNT(*) AS wierszy FROM kategorie
UNION ALL SELECT 'autorzy',          COUNT(*) FROM autorzy
UNION ALL SELECT 'produkty',         COUNT(*) FROM produkty
UNION ALL SELECT 'produkty_autorzy', COUNT(*) FROM produkty_autorzy
UNION ALL SELECT 'egzemplarze',      COUNT(*) FROM egzemplarze
UNION ALL SELECT 'klienci',          COUNT(*) FROM klienci
UNION ALL SELECT 'pracownicy',       COUNT(*) FROM pracownicy
UNION ALL SELECT 'wypozyczenia',     COUNT(*) FROM wypozyczenia
UNION ALL SELECT 'platnosci',        COUNT(*) FROM platnosci
UNION ALL SELECT 'rezerwacje',       COUNT(*) FROM rezerwacje
UNION ALL SELECT 'log_audyt',        COUNT(*) FROM log_audyt
ORDER BY 1;
