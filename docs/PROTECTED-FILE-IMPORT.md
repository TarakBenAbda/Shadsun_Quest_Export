# Protected guide file import — architecture and status

Created by Tarak Ben Abda – December 2026 · [Français](IMPORT-FICHIERS-PROTEGES.md)

## Current status (read first)

- The 2.0 engine reads **only** the native `#SQE-GUIDE-PACK v1` pack. It does not know how a pack was prepared.
- Other formats are converted **outside the game** with the local tool `tools/import_pack.py`.
- Shipped profiles: `native` (native pack), `sqe-route-v1` (`#SQE-ITINERAIRE v1` / `#SQE-ROUTE v1` routes) and `synthetic-protected-v1`, **a fictional test profile**.
- **No compatibility with a real protected file is claimed.** It will only be after the acceptance test below, with the file, the key and the profile specification supplied by their owner.
- No real file, no key and no production content is in the repository or the zip.

## Adapter registry

Each profile is a class in `tools/import_pack.py`: `detect(bytes)` (recognises its header, never by file extension), `read(bytes, key, limits)` (parses and checks the envelope, applies the profile's protection, verifies integrity **before** decrypting, bounds decompression, only ever interprets data), `normalize(intermediate, metadata)` (native pack keeping order, IDs, logic, metadata and unknown extensions; coverage report), `validate(pack)` (same rules as the add-on), `write(pack, folder)` (`.sqe.json`, paste text, fragments, report; never overwrites the source).

Default limits: 64 MiB input, 64 MiB after decompression, bounded key-derivation iterations. Any error (unknown format, profile mismatch, wrong key, tampered data, excessive decompression, unsupported instruction) gives a precise diagnosis and **no file**.

## The key

Typed through a **masked prompt** (`getpass`) only. Never a command argument, environment variable, configuration file, log, output, SavedVariables or AI export; a test checks it appears in no produced file. The add-on only receives the resulting native pack.

## Usage

```
python3 tools/import_pack.py --list-profiles
python3 tools/import_pack.py my_file.txt --out output
python3 tools/import_pack.py my_file.txt --out output --profile synthetic-protected-v1
```

## Fictional profile `synthetic-protected-v1`

Used to test the whole chain without real content; it imitates no existing format. Header `#SQE-SYNTHETIC-PROTECTED v1`, then `kdf=pbkdf2-sha256;iter=<n>;salt=<base64>;nonce=<base64>;tag=<base64>`, base64 data lines, `#END`. PBKDF2-HMAC-SHA256 derives 32 bytes for encryption and 32 for authentication; HMAC-SHA256 over parameters and ciphertext is checked first (constant-time); the test cipher is an HMAC-SHA256(key, nonce ‖ counter) keystream XOR; content is a zlib-compressed native pack with bounded decompression. It is a test bench, **not a modern security guarantee**; a future native protected format should use standard authenticated encryption.

## Later acceptance test (before any claim)

1. The owner supplies, locally, the file, the key and the exact profile specification (envelope, version, encoding, key handling, protection, compression, integrity, content format).
2. Add an independent adapter (libraries compatible with the project's GPL v3, legal notices kept).
3. Compare guide and step counts, hashes, references, conditions, localisation; test wrong key, tampering, big file, full import, reload and navigation.
4. The file and key are never added to the repository.
5. The add-on engine does not need to change if the native model covers the data; otherwise new data goes through the registry (`registryVersion`).

Not done in 2.0: a Lua adapter inside the add-on accepting a protected text and its key directly (the key would go through the game window and decrypting a big file there would be slow); the local tool remains the intended path.
