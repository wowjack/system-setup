# Secrets

Secrets are stored encrypted in this public repository with
[sops](https://github.com/getsops/sops) and decrypted on each machine by
[sops-nix](https://github.com/Mic92/sops-nix), on boot and on every switch.

| File | Contents |
| --- | --- |
| `secrets/secrets.yaml` | `user_password_hash` (login password), `ssh_id_ed25519` and `ssh_id_ed25519_pub` (SSH key pair, linked into `~/.ssh` on hosts with `local.development`) |
| `secrets/wireguard/<name>.conf` | One WireGuard VPN profile each, as downloaded from ProtonVPN (none yet; the folder is created with the first). Loaded into NetworkManager as profile `<name>` on hosts with `local.vpn`; never connects on its own. |
| `.sops.yaml` | The master key's public half. Anyone can encrypt with it; only the master key decrypts. |

**The master key** is a single age key (`AGE-SECRET-KEY-1…`). It is never in
this repository. It's kept in Bitwarden (secure note "system-setup sops master
key") and on each machine at `/persist/sops/age/keys.txt`, readable only by
root. Without it nothing can be decrypted, and because the password is a secret
too, **`user`'s password is locked: you can't log in**. If the Bitwarden note is
lost and no machine still has the key, the secrets are gone for good.

The commands below run from this repository with the development shell active
(`direnv allow` once), which provides `sops`, `age-keygen` and `mkpasswd`.
Editing needs the master key, so it runs as root. `TMPDIR=/dev/shm` keeps sops'
temporary plaintext copy in RAM.

| Task | Command |
| --- | --- |
| Edit `secrets/secrets.yaml` | `sudo env SOPS_AGE_KEY_FILE=/persist/sops/age/keys.txt TMPDIR=/dev/shm EDITOR=nano "$(command -v sops)" secrets/secrets.yaml` |
| Change the password | `mkpasswd -m yescrypt`, then edit `secrets/secrets.yaml` and replace `user_password_hash` with the output. `passwd` doesn't work: the configuration resets it. |
| Replace the SSH key | Edit `secrets/secrets.yaml` and paste the new keys into `ssh_id_ed25519` / `ssh_id_ed25519_pub`, each line indented by two spaces. |
| Add or replace a VPN profile (no master key needed) | `mkdir -p secrets/wireguard && sops encrypt --filename-override secrets/wireguard/<name>.conf <downloaded>.conf > secrets/wireguard/<name>.conf`, then delete the download. `<name>` is 1–15 characters of `a-z`, `0-9` and `-`. |
| Remove a VPN profile | `git rm secrets/wireguard/<name>.conf` (it is unloaded on the next switch) |
| Show a VPN profile | `sudo env SOPS_AGE_KEY_FILE=/persist/sops/age/keys.txt "$(command -v sops)" decrypt secrets/wireguard/<name>.conf` |

After any change: `git add` it, `nh os switch`, commit and push. Other machines
pick it up with `git pull` and `nh os switch`. `nh os switch` (and
`nix flake check`) refuses to build if any file under `secrets/` isn't
sops-encrypted, so a plaintext file is caught before it is committed.

A VPN profile's key may only be connected from one machine at a time (the
server would drop one of them). While connected, all internet traffic goes
through the VPN, and DNS lookups go only to the profile's DNS servers. The
local network (printers, the router) is still reached directly, but names
that only the router's DNS knows don't resolve until you disconnect. `nmcli connection modify --temporary <name> <setting> <value>` changes a
profile until the next reboot or until profiles are reloaded by a switch that
changes them.

## Putting the master key on a machine

When installing, the installer puts it there ([installation.md](installation.md)).
On an installed machine whose key is missing (deleted, or a reset), while you
are still logged in:

```sh
sudo install -d -m 700 /persist/sops/age
sudo sh -c 'umask 077; cat > /persist/sops/age/keys.txt'   # paste, Enter, Ctrl+D
sudo cat /persist/sops/age/keys.txt | age-keygen -y        # must print the age1… key in .sops.yaml
nh os switch
```

If you can no longer log in, boot a NixOS live USB, open Bitwarden's web vault
in Firefox and copy the key, then:

```sh
sudo mount -o subvol=/persist /dev/disk/by-partlabel/disk-main-root /mnt
sudo install -d -m 700 /mnt/sops/age
sudo sh -c 'umask 077; cat > /mnt/sops/age/keys.txt'       # paste, Enter, Ctrl+D
sudo umount /mnt
```

and reboot.

## Replacing the master key

Do this if the key may have leaked, or to retire it. Updating the secrets
requires the old key, so do it on a machine that has it.

1. Make a new key in RAM and save the file's contents to Bitwarden in place of
   the old note: `age-keygen -o /dev/shm/new-key.txt` (prints its public key).
2. Put the new public key on the `age:` line of `.sops.yaml`.
3. Re-encrypt every file to the new key, with a new data key (`rotate`):

   ```sh
   for f in secrets/secrets.yaml secrets/wireguard/*.conf; do
     sudo env SOPS_AGE_KEY_FILE=/persist/sops/age/keys.txt "$(command -v sops)" updatekeys -y "$f"
     SOPS_AGE_KEY_FILE=/dev/shm/new-key.txt sops rotate -i "$f"
   done
   ```

4. On every machine, replace `/persist/sops/age/keys.txt` with the new key
   (as in [Putting the master key on a machine](#putting-the-master-key-on-a-machine))
   before switching to the new files. Then `rm /dev/shm/new-key.txt`, commit,
   push, and `nh os switch` everywhere.
5. If the old key leaked, also replace the secrets themselves: the old
   encrypted files stay in the public git history and the old key still
   opens them. Change the password, make a new SSH key (and replace it on
   GitHub and servers), and revoke the WireGuard configurations in your Proton
   account and download new ones.
