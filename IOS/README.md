# GymManager iOS

Companion app nativa SwiftUI per GymManager. Usa gli stessi account e lo stesso progetto Supabase del gestionale in `Desktop/`; non contiene WebView e non mantiene un database applicativo alternativo.

## Requisiti

- macOS con Xcode 16.4 o successivo
- iOS 17 o successivo
- Swift 6
- accesso di rete al progetto Supabase GymManager
- per fotocamera e verifica upload: iPhone reale consigliato

Il progetto usa tramite Swift Package Manager `supabase-swift` dalla versione 2.55.1 fino alla successiva major esclusa.

## Apertura e configurazione

1. Aprire `IOS/GymManager.xcodeproj` con Xcode.
2. Attendere la risoluzione del pacchetto `supabase-swift`.
3. Selezionare il target **GymManager**, quindi impostare il proprio Development Team in Signing & Capabilities.
4. Verificare i valori client-safe in `Config/Base.xcconfig` oppure crearne una copia partendo da `Config/Base.xcconfig.example`.
5. Selezionare un simulatore iPhone con iOS 17+ e premere Run.

`SUPABASE_URL` e la publishable key sono valori pubblici destinati al client. Non aggiungere mai service role, secret key, password database o credenziali di provider esterni agli xcconfig, al plist o al codice Swift.

## Architettura

- `App/`: bootstrap, routing per ruolo e tab bar
- `Core/Auth`: login username/password, session restore e presenza
- `Core/Supabase`: configurazione e repository dati
- `Core/DesignSystem`: colori e componenti condivisi
- `Models/`: DTO coerenti con lo schema Desktop
- `Features/`: schermate Trainer e Super Admin
- `Resources/`: Info.plist, privacy manifest e asset originali GymManager
- `GymManagerTests/`: test unitari offline
- `docs/`: riferimento backend, matrice e QA/TODO

Il repository applicativo usa async/await. Le viste sono SwiftUI, con `NavigationStack`, `TabView`, `.refreshable`, `PhotosPicker` e wrapper nativo della fotocamera.

## Login e ruoli

Il login replica esattamente la convenzione Desktop:

- un identificatore che contiene `@` viene usato come email Supabase Auth;
- uno username viene normalizzato in minuscolo e trasformato in `username@accounts.gestionale.invalid`.

La password non viene memorizzata. La sessione Supabase usa lo storage Keychain dell’SDK. Dopo il login il profilo viene letto da `profiles`: solo `trainer` attivo e `super_admin` attivo vengono instradati alle rispettive interfacce. Un account pending/inactive/suspended vede una schermata bloccata.

## Funzioni Trainer

- Home compatta con KPI, prossimo appuntamento, Agenda e scadenze
- Calendario Giorno, Settimana e Mese
- creazione, modifica e cancellazione degli appuntamenti manuali
- appuntamenti generati da piano in sola lettura
- Agenda condivisa con Desktop: CRUD, priorità, data/ora e cliente opzionali, completamento
- ricerca e filtro clienti
- dettaglio cliente mobile-first
- workout e progressioni consultabili per settimana, con modifica del solo carico operativo sull'istanza del piano cliente attivo
- nutrizione in sola lettura con modalità, target, giorni, pasti, quantità e macro
- gallery foto, fotocamera/libreria, ridimensionamento e upload nello Storage esistente
- abbonamenti e registrazione pagamento tramite RPC condivisa
- profilo e logout

## Funzioni Super Admin

- dashboard aggregata
- Trainer totali e online
- clienti totali e attivi con lo stesso criterio del Desktop (`clients.status = active`)
- appuntamenti del giorno e piani attivi
- lista e dettaglio aggregato Trainer

Il mobile Super Admin non accede a questionari, note, foto o piani completi dei clienti.

## Funzioni Desktop-only

Restano intenzionalmente sul Desktop: editor workout e progressioni, librerie, editor nutrizione e alimenti, sostituzioni, questionario/check-in builder, configurazione dashboard, gestione account Trainer e amministrazione avanzata.

## Storage immagini

Le foto vengono compresse in JPEG (massimo 2000 px sul lato maggiore, qualità 0,82) e caricate nel bucket privato `client-documents`, usando il path già adottato dal Desktop:

`trainer-id/client-id/photos/photo-id-file-name`

I metadata vengono registrati in `client_photos`. Le URL visualizzate sono firmate e temporanee.

## Build e test

Da macOS:

```bash
xcodebuild -project IOS/GymManager.xcodeproj \
  -scheme GymManager \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  build test
```

I test unitari verificano mapping username, utility data e decoding della risposta amministrativa. I test di integrazione con account reali e RLS sono elencati in `docs/QA_CHECKLIST.md` e vanno eseguiti su un ambiente autorizzato.

## Sicurezza

- nessun service secret è stato copiato dal Desktop;
- Supabase resta l’unica source of truth;
- l’isolamento dati dipende dalle RLS esistenti, non dalla sola UI;
- gli endpoint amministrativi passano dalla Edge Function autorizzata;
- nessun token o password viene scritto nei log applicativi.

Per dettagli: `docs/BACKEND_REFERENCE.md`, `docs/FEATURE_MATRIX.md` e `docs/TODO.md`.
