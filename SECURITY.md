# Security policy

Please report security problems privately. Use **Security → Report a vulnerability** on this repository, which opens a private advisory, and don't open a public issue.

Include what you found, how to reproduce it, and which version or commit you tested. We aim to reply within a week.

The app has no accounts and no FirstDay server. The most useful areas to check are:
- Parsing of downloaded modules and imported backup files. Treat both as untrusted input.
- Deep link handling.
- Downloading SWORD modules from the FirstDay module list, CrossWire and eBible.org.
