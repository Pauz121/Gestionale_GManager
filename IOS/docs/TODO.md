# TODO e limiti verificati

## Richiedono macOS/Xcode o account QA

- eseguire build Debug/Release e test sul simulatore con Xcode 16.4+;
- impostare il Development Team per la firma;
- provare login Trainer e Super Admin reali;
- eseguire test incrociato RLS con due Trainer distinti;
- provare camera e upload su iPhone reale;
- verificare il risultato sul Desktop dopo creazione appuntamento, task, foto e rinnovo.

## Backend da valutare separatamente

- abilitare Realtime selettivamente per `appointments` e `trainer_notes` se si desidera sincronizzazione push. La V1 non modifica la publication;
- introdurre un controllo conflitti backend per appuntamenti manuali solo se si vuole cambiare anche la regola Desktop. Oggi il Desktop usa CRUD diretto;
- eventuali notifiche push richiedono APNs, registrazione device e backend dedicato;
- le local notification non sono incluse nella V1 per evitare reminder divergenti in assenza di una strategia di sincronizzazione.

## Funzioni opzionali non incluse

- sblocco biometrico: la sessione è già nel Keychain dell’SDK, ma non è stato aggiunto un gate Face ID/Touch ID;
- cache thumbnail persistente: `AsyncImage` usa il caching HTTP di sistema e signed URL temporanee;
- paginazione server con infinite scroll: le query V1 sono filtrate e limitate; utile oltre i limiti operativi documentati.

Non sono previsti workaround con service role nel client.
