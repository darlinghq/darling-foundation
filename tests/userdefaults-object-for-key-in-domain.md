# NSUserDefaults objectForKey:inDomain:

Build userdefaults-object-for-key-in-domain.m against Foundation (manual retain/release) and run it under Darling. Covers:

- `NSUserDefaults` responds to `objectForKey:inDomain:`.
- `NSGlobalDomain` returns persistent global values (both written via `setPersistentDomain:forName:` and `CFPreferencesSetValue` on `kCFPreferencesAnyApplication`).
- `NSArgumentDomain` and `NSRegistrationDomain` return values from their respective volatile domains.
- Custom persistent domains return their values; custom volatile domains return `nil`; when both share a name, persistent wins.
- Missing keys in a valid custom domain fall through to `NSRegistrationDomain`.
- Suite/app-domain values written to a suite are visible in that suite domain and not via an unrelated missing domain name.
- `nil` or empty (`@""`) `domainName` raises `NSInvalidArgumentException`, including when `key` is `nil`.
- `nil` `key` with a valid non-empty `domainName` returns `nil`.

Expected pass marker: `PASS_USERDEFAULTS_OBJECT_FOR_KEY_IN_DOMAIN`.
