# Offline sync

Dexie database `azaria`, store `pending_operations`.

A sale or an expense is saved on the phone when `navigator.onLine` is false, or when the RPC fails with a network error. The row keeps the same `client_operation_id` the server uses for idempotency. The screen says "Saved on this device" and returns to the daybook.

## States

| State | Meaning |
|---|---|
| `saved_on_device` | Waiting |
| `syncing` | The current send |
| `synced` | The server accepted it and the local row was deleted |
| `needs_attention` | The server rejected it (`AZ_*`), or the row belongs to a different signed-in user |

## Send order

`syncAll` reads rows by `createdAt` and sends them in that order. Success, including a replay of an operation the server already stored, deletes the row. A network failure puts it back to `saved_on_device` and adds 1 to `attempts`. Sending starts by itself (since 2026-12-05): when the app opens, when the phone comes back online, when the app comes back to the front, and after sign-in or a change of shop. The person can still tap **Send now** on the bar described below, or Sync on the Sync screen.

## The reminder bar

`SyncReminder.vue` sits at the top of every screen and shows one line, decided by `syncReminder()` in `src/lib/offline/reminder.ts`:

| State | When | What it says |
|---|---|---|
| `none` | Online, nothing waiting | Nothing |
| `offline` | No connection | Entries are being kept on this phone, with the count if any |
| `sending` | A send is running | Sending |
| `send` | Online, entries waiting | The count and **Send now** |
| `look` | An entry was refused | A link to the Sync screen to see why |

Signing out with unsent entries first tries to send them, then asks before leaving, because entries kept on the phone belong to the person who is signed in.

## Limits

Collections, transfers, reversals, and invites are not queued. They need a connection. Clearing the browser data deletes anything still marked saved on this device. The Sync screen says so, and the reminder bar is there so entries do not stay on the phone longer than they must.

Charges and buying on credit are not queued either. A queued entry dated on or before a closed day is refused when it is sent, and shows on the Sync screen with the reason.
