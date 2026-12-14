# WAROM Users app

Flutter client for the **Users** side of WAROM (discover chatters, chat, call, gifts, wallet, VIP).

## Run

```bash
cd "d:\warom\users app"
flutter pub get
flutter run --dart-define=WAROM_API_BASE=http://YOUR_API_HOST:PORT
```

Default API base is set in `lib/config.dart`.

## Account type

Registers and signs in with `account_type: user` (`kUserAccountType`).

## vs Chatters app

| | Users app | Chatters app |
|---|---|---|
| Discovers | Chatters | Users |
| Money | Wallet / buy coins / VIP | Income / withdraw |
| Live | Watch only | Host |
| Gifts | Send to chatters | Receive |
| Application ID | `ke.co.osl.warom_users` | chatters package |

## Notes

- Google / Apple sign-in is gated by `kSocialAuthEnabled` (off until OAuth is configured).
