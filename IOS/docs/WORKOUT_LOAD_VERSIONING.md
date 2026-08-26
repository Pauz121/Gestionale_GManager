# Carichi workout iOS: versioning e sincronizzazione

## Ambito

L'app iOS modifica esclusivamente il carico operativo dell'istanza di esercizio presente in un piano cliente attivo. Non modifica la libreria esercizi, i modelli workout, serie, ripetizioni, recupero, RIR, sessioni o progressioni.

## Modello dati

La migration Supabase `add_versioned_client_workout_loads` introduce `public.client_workout_load_overrides` con una riga per coppia:

- `client_workout_exercise_id`;
- `effective_from_week`.

Ogni riga contiene anche `trainer_id`, `client_id`, `client_workout_plan_id` e `load_kg`. La migration `index_versioned_client_workout_loads` aggiunge gli indici di supporto per cliente e piano.

Il valore valido per una settimana è l'override con `effective_from_week` più alto che non supera la settimana visualizzata. In assenza di override viene usato `workout_plan_exercises.load_kg`.

## Regola effective-from

Una modifica effettuata durante la settimana corrente entra in vigore dalla stessa settimana e resta valida per le successive, fino a un nuovo override. Le settimane precedenti non vengono riscritte. Più modifiche nella stessa settimana aggiornano la versione di quella settimana.

La settimana effettiva viene calcolata dal database usando `starts_on`, `duration_weeks` e `current_date`; il client non può inviarla.

## Sicurezza

L'iPhone chiama `set_client_workout_exercise_load(p_exercise_id, p_load_kg)`. La funzione:

- deriva il Trainer da `auth.uid()` e richiede profilo Trainer attivo;
- verifica ownership coerente su esercizio, sessione, piano e cliente;
- accetta solo piani cliente pubblicati e attivi;
- rifiuta un esercizio senza carico iniziale;
- limita il valore all'intervallo tecnico `0...10000` kg;
- non accetta `trainer_id`, `client_id`, piano o settimana dal client.

La tabella ha RLS attiva. `anon` non ha privilegi; `authenticated` può soltanto leggere le proprie righe. La scrittura avviene tramite la RPC autorizzata.

## Compatibilità Desktop

Dopo aver scritto la versione, la RPC aggiorna anche `workout_plan_exercises.load_kg` sull'istanza specifica. Il Desktop continua quindi a leggere immediatamente l'ultimo carico senza alcuna modifica al codice Desktop. Lo storico resta nella tabella degli override per iOS e per future viste/grafici.

## Progressioni

Le progressioni attuali governano serie, ripetizioni, volume e istruzioni testuali; non memorizzano una sequenza numerica di kg. Quando un esercizio progressivo possiede comunque `load_kg`, questo è trattato come carico operativo del cliente ed è modificabile. Se `load_kg` è assente, l'app lo mostra bloccato e non inventa un valore.

## Verifica richiesta su macOS

Eseguire i test `GymManagerTests` e una prova con due Trainer autenticati:

1. Trainer A modifica una propria istanza e verifica la persistenza dopo il riavvio;
2. la stessa `exercise_id` in un'altra sessione non cambia;
3. selezionando una settimana precedente resta visibile il valore storico;
4. Trainer A prova l'UUID di un'istanza del Trainer B e riceve un errore di autorizzazione.
