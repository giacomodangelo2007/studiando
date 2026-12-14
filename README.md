# Studiando

App di studio personale con Gemini (Android e Windows):

- materiale da testo, foto, PDF, Word, PowerPoint e lezioni registrate;
- riassunti, flashcard con ripetizione spaziata, quiz e interrogazioni con voto;
- chat scritta sui propri documenti e tutor a voce, con le conversazioni salvate;
- mappe e schemi creati in automatico, a voce o a mano, sempre modificabili;
- interfaccia e risposte in italiano o inglese;
- data d'esame, piano del giorno e andamento dei voti;
- condivisione di un materiale con un compagno e ricerche sul web.

La chiave API si inserisce in **Impostazioni** e resta cifrata sul dispositivo.
Non caricare dati sensibili. Per distribuire l'app ad altri nel SEE le
condizioni di Gemini richiedono il piano a pagamento e utenti maggiorenni.

## Avvio

**Android** (telefono con debug USB attivo):

    flutter run

**Windows** serve una volta, da *Visual Studio Installer → Visual Studio 2022 →
Modifica*: il carico di lavoro **Sviluppo di applicazioni desktop con C++** e il
componente **C++ ATL**. Poi:

    flutter run -d windows

## Controlli

    flutter analyze
    flutter test

Prova dei modelli con la propria chiave (consuma poche richieste):

    GEMINI_API_KEY=... dart run tool/probe.dart [text decision embed live tts transcribe agent]

La catena dei modelli per ogni funzione è in `lib/gemini/models.dart`.
La ricerca Google non è gratuita: il web si raggiunge solo con l'agente Antigravity.

L'icona si rigenera con `python tool/make_icon.py`.
I font in `assets/fonts` sono distribuiti con licenza OFL.

## English

Personal study app powered by Gemini (Android and Windows): summaries, flashcards,
quizzes, oral exams, document chat, voice tutor and mind maps. The interface is
available in English and Italian (Settings → Language).
