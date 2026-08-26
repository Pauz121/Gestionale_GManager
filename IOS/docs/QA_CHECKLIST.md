# QA checklist iOS

## Build

- [ ] risoluzione SPM `supabase-swift`
- [ ] build Debug su simulatore iPhone iOS 17+
- [ ] build Release senza warning bloccanti
- [ ] unit test `GymManagerTests`

## Auth

- [ ] login con username Trainer Desktop
- [ ] login con identificatore email supportato
- [ ] routing Trainer
- [ ] routing Super Admin
- [ ] account inattivo bloccato
- [ ] session restore dopo riapertura
- [ ] logout e rimozione sessione
- [ ] rete assente: errore controllato

## Trainer

- [ ] Home con conteggi reali
- [ ] calendario Giorno/Settimana/Mese
- [ ] appuntamento iOS visibile su Desktop
- [ ] appuntamento Desktop visibile dopo refresh iOS
- [ ] occorrenza generata da piano read-only
- [ ] task iOS visibile su Desktop
- [ ] completamento task Desktop visibile dopo refresh iOS
- [ ] ricerca/filtro clienti
- [ ] workout con sola modifica del carico operativo consentito
- [ ] progressione settimana corrente e selezione settimana
- [ ] modifica carico con virgola italiana, rollback su errore e persistenza dopo riavvio
- [ ] stessa `exercise_id` in due sessioni: cambia soltanto l'istanza selezionata
- [ ] settimane precedenti mantengono il carico storico
- [ ] nutrizione senza editor
- [ ] upload foto, metadata e signed URL
- [ ] rinnovo pagamento con nuova scadenza coerente

## Sicurezza

- [ ] Trainer A non legge Clienti Trainer B
- [ ] Trainer A non legge appuntamenti/Agenda Trainer B
- [ ] Trainer A non legge workout/nutrizione Trainer B
- [ ] Trainer A non modifica il carico di un'istanza workout Trainer B
- [ ] Trainer A non legge o carica foto nel path Trainer B
- [ ] Trainer A non legge pagamenti Trainer B
- [ ] Trainer non può invocare `admin-dashboard`
- [ ] nessun token/password nei log

## Super Admin

- [ ] conteggi uguali al Desktop
- [ ] criterio cliente attivo = `status active`
- [ ] stato online entro finestra backend
- [ ] dettaglio Trainer soltanto aggregato
- [ ] nessun accesso a foto/questionari/note/diete cliente
