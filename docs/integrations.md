# Integrations

Two optional add-ons that let a face match unlock things the PAM stack does not
reach: the **rbw** (Bitwarden) master-password prompt, and the **GNOME login
keyring** after a face login. Both follow the project's rule: a face match may
only *add* a way in. Any failure, refusal or error falls back to the normal
password prompt, exactly as if the integration were not installed.

Both need the system integration first (`sudo packaging/install.sh` and an
enrollment), because they reuse the root-side decision in `irfa-pam-verify`
rather than keeping a second, user-writable enrollment store.

## The shared helper: `irfa-verify-self`

`packaging/irfa-verify-self` face-checks **the user who invoked sudo, and
nobody else**. It takes no arguments; the identity comes from `SUDO_USER`,
which sudo sets and the caller cannot choose. Each integration installs one
sudoers rule that allows exactly that path with an empty argument list (the
trailing `""` forbids any argument), validated with `visudo` before and after
it is installed. Exit codes are `irfa-pam-verify`'s: 0 match, 1 no match,
2 unusable.

## rbw: face-first pinentry

rbw asks for the master password through a *pinentry* program.
`pinentry-irfa` speaks the same protocol and, **for master-password prompts
only**, tries in order:

1. a face match (`sudo -n irfa-verify-self`), and
2. the master password stored in the GNOME keyring — read only if the keyring
   is already unlocked, so it never triggers a keyring dialog of its own.

In every other case it hands the whole conversation to the real pinentry
(`pinentry-gnome3`, or `$IRFA_REAL_PINENTRY`): other prompts (TOTP, API key),
a locked keyring, no stored secret, no face match, any error, and **any retry
within 30 seconds of a face answer** — a second prompt that soon means the
stored password was rejected, so it is never offered again. Decisions are
logged to syslog under `pinentry-irfa`.

```bash
sudo integrations/rbw/install.sh $USER      # irfa-verify-self + its sudoers rule, pinentry-irfa, irfa-rbw-store
irfa-rbw-store                              # once; again after changing the master password
rbw config set pinentry pinentry-irfa
```

`irfa-rbw-store` reads the password from the terminal without echo (via
`secret-tool`); it never appears in argv, the environment or shell history.

Undo:

```bash
rbw config set pinentry pinentry-gnome3
secret-tool clear service rbw-irfa account "$USER"
sudo rm /etc/sudoers.d/irfa-verify-self /usr/local/bin/{irfa-verify-self,pinentry-irfa,irfa-rbw-store}
```

**What it trades:** the master password lives in your login keyring. Anything
already running in your unlocked session can read that keyring anyway; the
integration adds no new reader, only a new way to *answer* the prompt.

## GNOME keyring: unlock after a face login

This closes the [keyring caveat](../README.md#caveat-the-gnome-keyring): a face
match at a cold GDM login short-circuits the stack, so `pam_gnome_keyring`
never receives the password and the keyring stays locked.

- `irfa-keyring-store` (run once with sudo) seals your login password to this
  machine's **TPM** with `systemd-creds`, in `/var/lib/irfa/$USER.keyring.cred`.
  The file is useless on any other machine.
- At session start, the user service `irfa-keyring-unlock` checks whether the
  login keyring is locked. After a password login it is not, and the service
  does nothing — the camera is not touched.
- After a face login it is locked: the service asks root for the sealed
  password. `irfa-keyring-release` releases it **only after a fresh face
  match**, and `irfa-keyring-feed` hands it to the running
  `gnome-keyring-daemon` over D-Bus (never in argv or the environment).
- Any failure leaves the keyring locked, as it would be without this. Results
  are logged under `irfa-keyring`.

```bash
sudo integrations/keyring/install.sh $USER  # scripts, user service, one sudoers rule
sudo irfa-keyring-store                     # once; again after changing your login password
systemctl --user enable irfa-keyring-unlock.service
```

Check it after a face login at boot:

```bash
journalctl -t irfa-keyring -b    # expect: "login keyring unlocked after face login"
```

Undo:

```bash
systemctl --user disable irfa-keyring-unlock.service
sudo rm /etc/sudoers.d/irfa-keyring-release /var/lib/irfa/$USER.keyring.cred \
        /usr/local/bin/irfa-keyring-{release,store,unlock,feed} \
        /usr/lib/systemd/user/irfa-keyring-unlock.service
```

**Fragility:** `irfa-keyring-feed` uses gnome-keyring's own
`UnlockWithMasterPassword` method, which lives on an interface gnome-keyring
itself names *InternalUnsupportedGuiltRiddenInterface*. It works today, but a
gnome-keyring update may remove it. If that happens, the service logs "keyring
still locked after attempt" and you are back to the documented caveat —
nothing else breaks.
