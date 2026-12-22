# AdminPanel Mobile 0.75.7

## Fix: a test that read the code too literally
0.75.6 added the certificate to Home's key (so a proved new certificate gives a fresh connection). The 0.75.4 test still looked for the old line, word for word, and failed. It now checks what matters: the key changes with the server, its address and its certificate. The app itself is unchanged.
