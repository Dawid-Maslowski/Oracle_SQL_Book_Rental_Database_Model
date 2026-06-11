-- =============================================================================
--  01_ddl.sql  -  Wypozyczalnia ksiazek
--  Tworzenie struktury bazy danych:
--    * sekwencje
--    * tabele
--    * wiezy integralnosci (PK, FK, UNIQUE, CHECK, NOT NULL)
--    * komentarze
--    * indeksy
--
--  Skrypt jest idempotentny - mozna uruchamiac wielokrotnie.
--  Najpierw usuwa istniejace obiekty, potem tworzy je od nowa.
-- =============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK OFF
SET DEFINE OFF

PROMPT
PROMPT =============================================================================
PROMPT  Wypozyczalnia ksiazek - tworzenie schematu
PROMPT =============================================================================


-- =============================================================================
--  1. CZYSZCZENIE - usuniecie obiektow z poprzedniego uruchomienia
-- =============================================================================
PROMPT
PROMPT --- Usuwanie istniejacych obiektow ---

BEGIN
   FOR t IN (SELECT table_name
               FROM user_tables
              WHERE table_name IN (
                    'LOG_AUDYT', 'REZERWACJE', 'PLATNOSCI', 'WYPOZYCZENIA',
                    'EGZEMPLARZE', 'PRODUKTY_AUTORZY', 'PRODUKTY',
                    'PRACOWNICY', 'KLIENCI', 'AUTORZY', 'KATEGORIE'))
   LOOP
      EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name
                     || ' CASCADE CONSTRAINTS PURGE';
   END LOOP;

   FOR s IN (SELECT sequence_name
               FROM user_sequences
              WHERE sequence_name IN (
                    'KATEGORIE_SEQ', 'AUTORZY_SEQ', 'KLIENCI_SEQ',
                    'PRACOWNICY_SEQ', 'PRODUKTY_SEQ', 'EGZEMPLARZE_SEQ',
                    'WYPOZYCZENIA_SEQ', 'PLATNOSCI_SEQ', 'REZERWACJE_SEQ',
                    'LOG_AUDYT_SEQ'))
   LOOP
      EXECUTE IMMEDIATE 'DROP SEQUENCE ' || s.sequence_name;
   END LOOP;
END;
/


-- =============================================================================
--  2. SEKWENCJE - generatory kluczy glownych
-- =============================================================================
PROMPT
PROMPT --- Tworzenie sekwencji ---

CREATE SEQUENCE kategorie_seq    START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE autorzy_seq      START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE klienci_seq      START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE pracownicy_seq   START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE produkty_seq     START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE egzemplarze_seq  START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE wypozyczenia_seq START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE platnosci_seq    START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE rezerwacje_seq   START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE log_audyt_seq    START WITH 1 INCREMENT BY 1 NOCACHE;


-- =============================================================================
--  3. TABELE - kolejnosc wg zaleznosci kluczy obcych
-- =============================================================================


-- -----------------------------------------------------------------------------
--  3.1  KATEGORIE  -  slownik gatunkow ksiazek
-- -----------------------------------------------------------------------------
PROMPT
PROMPT --- Tworzenie tabeli: KATEGORIE ---

CREATE TABLE kategorie (
    kategoria_id  NUMBER         DEFAULT kategorie_seq.NEXTVAL,
    nazwa         VARCHAR2(50)   NOT NULL,
    opis          VARCHAR2(200),
    CONSTRAINT kategorie_pk        PRIMARY KEY (kategoria_id),
    CONSTRAINT kategorie_nazwa_uk  UNIQUE (nazwa)
);

COMMENT ON TABLE  kategorie       IS 'Slownik kategorii (gatunkow) ksiazek';
COMMENT ON COLUMN kategorie.nazwa IS 'Unikalna nazwa kategorii';
COMMENT ON COLUMN kategorie.opis  IS 'Opcjonalny opis kategorii';


-- -----------------------------------------------------------------------------
--  3.2  AUTORZY  -  slownik autorow ksiazek
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: AUTORZY ---

CREATE TABLE autorzy (
    autor_id       NUMBER         DEFAULT autorzy_seq.NEXTVAL,
    imie           VARCHAR2(50),
    nazwisko       VARCHAR2(50)   NOT NULL,
    narodowosc     VARCHAR2(50),
    rok_urodzenia  NUMBER(4),
    CONSTRAINT autorzy_pk       PRIMARY KEY (autor_id),
    CONSTRAINT autorzy_rok_chk  CHECK (rok_urodzenia BETWEEN 1000 AND 2100)
);

COMMENT ON TABLE  autorzy           IS 'Autorzy ksiazek';
COMMENT ON COLUMN autorzy.imie      IS 'Imie autora (moze byc NULL dla anonimow)';
COMMENT ON COLUMN autorzy.nazwisko  IS 'Nazwisko lub nazwa autora';


-- -----------------------------------------------------------------------------
--  3.3  KLIENCI  -  zarejestrowani uzytkownicy wypozyczalni
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: KLIENCI ---

CREATE TABLE klienci (
    klient_id         NUMBER         DEFAULT klienci_seq.NEXTVAL,
    imie              VARCHAR2(30)   NOT NULL,
    nazwisko          VARCHAR2(50)   NOT NULL,
    email             VARCHAR2(100)  NOT NULL,
    telefon           VARCHAR2(15),
    data_rejestracji  DATE           DEFAULT SYSDATE NOT NULL,
    status            VARCHAR2(20)   DEFAULT 'aktywny' NOT NULL,
    CONSTRAINT klienci_pk         PRIMARY KEY (klient_id),
    CONSTRAINT klienci_email_uk   UNIQUE (email),
    CONSTRAINT klienci_email_chk  CHECK (email LIKE '%@%'),
    CONSTRAINT klienci_status_chk CHECK (status IN
                  ('aktywny', 'zawieszony', 'zablokowany'))
);

COMMENT ON TABLE  klienci         IS 'Zarejestrowani klienci wypozyczalni';
COMMENT ON COLUMN klienci.email   IS 'Adres email - unikalny, sluzy do logowania i powiadomien';
COMMENT ON COLUMN klienci.status  IS 'Status konta: aktywny / zawieszony / zablokowany';


-- -----------------------------------------------------------------------------
--  3.4  PRACOWNICY  -  obsluga wypozyczalni
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: PRACOWNICY ---

CREATE TABLE pracownicy (
    pracownik_id       NUMBER         DEFAULT pracownicy_seq.NEXTVAL,
    imie               VARCHAR2(30)   NOT NULL,
    nazwisko           VARCHAR2(50)   NOT NULL,
    stanowisko         VARCHAR2(40)   NOT NULL,
    login              VARCHAR2(30)   NOT NULL,
    data_zatrudnienia  DATE           DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pracownicy_pk             PRIMARY KEY (pracownik_id),
    CONSTRAINT pracownicy_login_uk       UNIQUE (login),
    CONSTRAINT pracownicy_stanowisko_chk CHECK (stanowisko IN
                  ('Bibliotekarz', 'Starszy bibliotekarz', 'Kierownik'))
);

COMMENT ON TABLE  pracownicy             IS 'Pracownicy wypozyczalni';
COMMENT ON COLUMN pracownicy.login       IS 'Unikalny login do systemu';
COMMENT ON COLUMN pracownicy.stanowisko  IS 'Stanowisko: Bibliotekarz / Starszy bibliotekarz / Kierownik';


-- -----------------------------------------------------------------------------
--  3.5  PRODUKTY  -  tytuly ksiazek  (FK -> kategorie)
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: PRODUKTY ---

CREATE TABLE produkty (
    produkt_id      NUMBER         DEFAULT produkty_seq.NEXTVAL,
    kategoria_id    NUMBER         NOT NULL,
    tytul           VARCHAR2(150)  NOT NULL,
    isbn            VARCHAR2(17),
    rok_wydania     NUMBER(4),
    stawka_dzienna  NUMBER(5,2)    NOT NULL,
    opis            VARCHAR2(500),
    CONSTRAINT produkty_pk           PRIMARY KEY (produkt_id),
    CONSTRAINT produkty_kategoria_fk FOREIGN KEY (kategoria_id)
                                     REFERENCES kategorie (kategoria_id),
    CONSTRAINT produkty_isbn_uk      UNIQUE (isbn),
    CONSTRAINT produkty_rok_chk      CHECK (rok_wydania BETWEEN 1450 AND 2100),
    CONSTRAINT produkty_stawka_chk   CHECK (stawka_dzienna >= 0)
);

COMMENT ON TABLE  produkty                IS 'Tytuly ksiazek dostepne w wypozyczalni';
COMMENT ON COLUMN produkty.tytul          IS 'Tytul ksiazki';
COMMENT ON COLUMN produkty.isbn           IS 'Numer ISBN-13 (moze byc NULL dla starszych pozycji)';
COMMENT ON COLUMN produkty.stawka_dzienna IS 'Oplata za jeden dzien wypozyczenia (PLN)';


-- -----------------------------------------------------------------------------
--  3.6  PRODUKTY_AUTORZY  -  tabela laczaca M:N (produkty - autorzy)
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: PRODUKTY_AUTORZY ---

CREATE TABLE produkty_autorzy (
    produkt_id  NUMBER        NOT NULL,
    autor_id    NUMBER        NOT NULL,
    rola        VARCHAR2(20)  DEFAULT 'autor' NOT NULL,
    CONSTRAINT prod_aut_pk          PRIMARY KEY (produkt_id, autor_id),
    CONSTRAINT prod_aut_produkt_fk  FOREIGN KEY (produkt_id)
                                    REFERENCES produkty (produkt_id),
    CONSTRAINT prod_aut_autor_fk    FOREIGN KEY (autor_id)
                                    REFERENCES autorzy (autor_id),
    CONSTRAINT prod_aut_rola_chk    CHECK (rola IN
                  ('autor', 'tlumacz', 'redaktor'))
);

COMMENT ON TABLE  produkty_autorzy      IS 'Relacja M:N miedzy produktami a autorami (klucz zlozony)';
COMMENT ON COLUMN produkty_autorzy.rola IS 'Rola osoby przy ksiazce: autor / tlumacz / redaktor';


-- -----------------------------------------------------------------------------
--  3.7  EGZEMPLARZE  -  fizyczne sztuki ksiazek  (FK -> produkty)
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: EGZEMPLARZE ---

CREATE TABLE egzemplarze (
    egzemplarz_id  NUMBER        DEFAULT egzemplarze_seq.NEXTVAL,
    produkt_id     NUMBER        NOT NULL,
    sygnatura      VARCHAR2(20)  NOT NULL,
    status         VARCHAR2(20)  DEFAULT 'dostepny' NOT NULL,
    stan           VARCHAR2(20)  DEFAULT 'dobry'    NOT NULL,
    data_zakupu    DATE          DEFAULT SYSDATE    NOT NULL,
    CONSTRAINT egzemplarze_pk          PRIMARY KEY (egzemplarz_id),
    CONSTRAINT egzemplarze_produkt_fk  FOREIGN KEY (produkt_id)
                                       REFERENCES produkty (produkt_id),
    CONSTRAINT egzemplarze_sygn_uk     UNIQUE (sygnatura),
    CONSTRAINT egzemplarze_status_chk  CHECK (status IN
                  ('dostepny', 'wypozyczony', 'w naprawie', 'wycofany')),
    CONSTRAINT egzemplarze_stan_chk    CHECK (stan IN
                  ('nowy', 'dobry', 'zuzyty', 'zniszczony'))
);

COMMENT ON TABLE  egzemplarze            IS 'Fizyczne egzemplarze ksiazek';
COMMENT ON COLUMN egzemplarze.sygnatura  IS 'Unikalny kod egzemplarza (np. kod kreskowy)';
COMMENT ON COLUMN egzemplarze.status     IS 'Status dostepnosci egzemplarza';
COMMENT ON COLUMN egzemplarze.stan       IS 'Stan fizyczny egzemplarza';


-- -----------------------------------------------------------------------------
--  3.8  WYPOZYCZENIA  -  serce systemu  (FK -> klienci, egzemplarze, pracownicy)
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: WYPOZYCZENIA ---

CREATE TABLE wypozyczenia (
    wypozyczenie_id          NUMBER  DEFAULT wypozyczenia_seq.NEXTVAL,
    klient_id                NUMBER  NOT NULL,
    egzemplarz_id            NUMBER  NOT NULL,
    pracownik_id             NUMBER  NOT NULL,
    data_wypozyczenia        DATE    DEFAULT SYSDATE NOT NULL,
    data_planowanego_zwrotu  DATE    NOT NULL,
    data_zwrotu              DATE,
    CONSTRAINT wypozyczenia_pk             PRIMARY KEY (wypozyczenie_id),
    CONSTRAINT wypozyczenia_klient_fk      FOREIGN KEY (klient_id)
                                           REFERENCES klienci (klient_id),
    CONSTRAINT wypozyczenia_egzemplarz_fk  FOREIGN KEY (egzemplarz_id)
                                           REFERENCES egzemplarze (egzemplarz_id),
    CONSTRAINT wypozyczenia_pracownik_fk   FOREIGN KEY (pracownik_id)
                                           REFERENCES pracownicy (pracownik_id),
    CONSTRAINT wypozyczenia_termin_chk     CHECK (data_planowanego_zwrotu
                                                  > data_wypozyczenia),
    CONSTRAINT wypozyczenia_zwrot_chk      CHECK (data_zwrotu IS NULL
                                                  OR data_zwrotu >= data_wypozyczenia)
);

COMMENT ON TABLE  wypozyczenia                          IS 'Wypozyczenia egzemplarzy ksiazek - centralna tabela operacyjna';
COMMENT ON COLUMN wypozyczenia.data_planowanego_zwrotu  IS 'Termin, do ktorego klient powinien zwrocic egzemplarz';
COMMENT ON COLUMN wypozyczenia.data_zwrotu              IS 'Faktyczna data zwrotu - NULL oznacza wypozyczenie aktywne';


-- -----------------------------------------------------------------------------
--  3.9  PLATNOSCI  -  oplaty i kary  (FK -> wypozyczenia)
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: PLATNOSCI ---

CREATE TABLE platnosci (
    platnosc_id      NUMBER       DEFAULT platnosci_seq.NEXTVAL,
    wypozyczenie_id  NUMBER       NOT NULL,
    kwota            NUMBER(7,2)  NOT NULL,
    typ              VARCHAR2(20) NOT NULL,
    data_platnosci   DATE         DEFAULT SYSDATE NOT NULL,
    czy_zaplacona    CHAR(1)      DEFAULT 'N'     NOT NULL,
    CONSTRAINT platnosci_pk               PRIMARY KEY (platnosc_id),
    CONSTRAINT platnosci_wypozyczenie_fk  FOREIGN KEY (wypozyczenie_id)
                                          REFERENCES wypozyczenia (wypozyczenie_id),
    CONSTRAINT platnosci_kwota_chk        CHECK (kwota >= 0),
    CONSTRAINT platnosci_typ_chk          CHECK (typ IN ('oplata', 'kara')),
    CONSTRAINT platnosci_zaplacona_chk    CHECK (czy_zaplacona IN ('T', 'N'))
);

COMMENT ON TABLE  platnosci               IS 'Oplaty za wypozyczenie i kary za zwloke';
COMMENT ON COLUMN platnosci.typ           IS 'Typ platnosci: oplata (za wypozyczenie) / kara (za zwloke)';
COMMENT ON COLUMN platnosci.czy_zaplacona IS 'Flaga T/N - czy klient juz uregulowal naleznosc';


-- -----------------------------------------------------------------------------
--  3.10  REZERWACJE  -  rezerwacje tytulu  (FK -> klienci, produkty)
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: REZERWACJE ---

CREATE TABLE rezerwacje (
    rezerwacja_id    NUMBER        DEFAULT rezerwacje_seq.NEXTVAL,
    klient_id        NUMBER        NOT NULL,
    produkt_id       NUMBER        NOT NULL,
    data_rezerwacji  DATE          DEFAULT SYSDATE NOT NULL,
    status           VARCHAR2(20)  DEFAULT 'oczekujaca' NOT NULL,
    CONSTRAINT rezerwacje_pk          PRIMARY KEY (rezerwacja_id),
    CONSTRAINT rezerwacje_klient_fk   FOREIGN KEY (klient_id)
                                      REFERENCES klienci (klient_id),
    CONSTRAINT rezerwacje_produkt_fk  FOREIGN KEY (produkt_id)
                                      REFERENCES produkty (produkt_id),
    CONSTRAINT rezerwacje_status_chk  CHECK (status IN
                  ('oczekujaca', 'zrealizowana', 'anulowana'))
);

COMMENT ON TABLE  rezerwacje         IS 'Rezerwacje tytulow przez klientow (na poziomie produktu, nie egzemplarza)';
COMMENT ON COLUMN rezerwacje.status  IS 'Status rezerwacji: oczekujaca / zrealizowana / anulowana';


-- -----------------------------------------------------------------------------
--  3.11  LOG_AUDYT  -  uniwersalna tabela audytowa (bez FK)
-- -----------------------------------------------------------------------------
PROMPT --- Tworzenie tabeli: LOG_AUDYT ---

CREATE TABLE log_audyt (
    log_id        NUMBER        DEFAULT log_audyt_seq.NEXTVAL,
    tabela        VARCHAR2(30)  NOT NULL,
    id_rekordu    NUMBER,
    operacja      VARCHAR2(10)  NOT NULL,
    stary_status  VARCHAR2(30),
    nowy_status   VARCHAR2(30),
    data_zmiany   DATE          DEFAULT SYSDATE NOT NULL,
    uzytkownik    VARCHAR2(30)  DEFAULT USER    NOT NULL,
    CONSTRAINT log_audyt_pk           PRIMARY KEY (log_id),
    CONSTRAINT log_audyt_operacja_chk CHECK (operacja IN
                  ('INSERT', 'UPDATE', 'DELETE'))
);

COMMENT ON TABLE  log_audyt             IS 'Uniwersalna tabela audytowa - zapisywana przez wyzwalacze';
COMMENT ON COLUMN log_audyt.tabela      IS 'Nazwa tabeli, ktorej dotyczy zmiana';
COMMENT ON COLUMN log_audyt.id_rekordu  IS 'Identyfikator zmienionego rekordu w tabeli zrodlowej';
COMMENT ON COLUMN log_audyt.operacja    IS 'Rodzaj operacji DML: INSERT / UPDATE / DELETE';


-- =============================================================================
--  4. INDEKSY DODATKOWE
--    Oracle automatycznie tworzy indeksy na PK i UNIQUE.
--    Tutaj dodajemy indeksy na kluczach obcych (zalecane - przyspieszaja
--    zlaczenia i unikamy lockow przy DML na rodzicu) oraz indeksy biznesowe
--    pod najczestsze zapytania.
-- =============================================================================
PROMPT
PROMPT --- Tworzenie indeksow dodatkowych ---

-- indeksy na kluczach obcych
CREATE INDEX produkty_kategoria_ix    ON produkty       (kategoria_id);
CREATE INDEX prod_aut_autor_ix        ON produkty_autorzy (autor_id);
CREATE INDEX egzemplarze_produkt_ix   ON egzemplarze    (produkt_id);
CREATE INDEX wypoz_klient_ix          ON wypozyczenia   (klient_id);
CREATE INDEX wypoz_egzemplarz_ix      ON wypozyczenia   (egzemplarz_id);
CREATE INDEX wypoz_pracownik_ix       ON wypozyczenia   (pracownik_id);
CREATE INDEX platnosci_wypoz_ix       ON platnosci      (wypozyczenie_id);
CREATE INDEX rezerwacje_klient_ix     ON rezerwacje     (klient_id);
CREATE INDEX rezerwacje_produkt_ix    ON rezerwacje     (produkt_id);

-- indeks biznesowy: szybkie wyszukiwanie dostepnych egzemplarzy danego tytulu
CREATE INDEX egzemplarze_status_ix    ON egzemplarze    (produkt_id, status);

-- indeks biznesowy: aktywne wypozyczenia (data_zwrotu IS NULL)
CREATE INDEX wypoz_aktywne_ix         ON wypozyczenia   (data_zwrotu);


-- =============================================================================
--  5. PODSUMOWANIE
-- =============================================================================
PROMPT
PROMPT =============================================================================
PROMPT  Schemat utworzony pomyslnie.
PROMPT =============================================================================

SET FEEDBACK ON

-- szybki przeglad utworzonych obiektow:
SELECT object_type, COUNT(*) AS liczba
  FROM user_objects
 WHERE object_type IN ('TABLE', 'SEQUENCE', 'INDEX')
 GROUP BY object_type
 ORDER BY object_type;
