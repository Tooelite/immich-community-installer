# Immich Community Installer

**Native Immich on Proxmox VE with protection against automatic asset removal and optional read-only SSHFS libraries.**

This fork of [Community Scripts — Proxmox VE](https://github.com/community-scripts/ProxmoxVE) is intended for installations that keep their original photos and videos on separate storage and use Immich to index, organize and view them. It builds Immich in an LXC without Docker, using the upstream installer and a release-specific source patch.

## Why protect existing assets?

A temporarily unavailable storage server, disconnected network mount or changed library exclusion pattern must not be mistaken for an intentional decision to delete photos from Immich. Read-only storage protects the original files from writes through that mount, but does not by itself protect their database entries, album membership or associated information.

The fork adds a system-wide setting that retains existing asset records in these situations while keeping normal indexing and explicit user-controlled deletion available.

## Protect existing assets

In the Immich administration interface, open **Administration → Settings → External Library**.

The additional **Protect existing assets** switch is enabled by default. Change it and click **Save** to configure the behavior. Library watching and periodic scanning remain independently configurable.

![Immich administration – External Library settings with Protect existing assets enabled](.github/assets/immich-protection-en.webp)

*The enabled protection switch in the English Immich administration interface.*

| Operation | Protection enabled | Protection disabled |
| --- | --- | --- |
| Existing external file is missing or inaccessible during a scan | Retain its asset record | Standard Immich behavior |
| File watcher reports an unlink event | Do not automatically remove the asset | Standard Immich behavior |
| Import paths or exclusion patterns change | Retain existing asset records | Standard Immich behavior |
| Scheduled trash expiration | Disabled for **all assets**, including uploads | Standard Immich behavior |
| Motion photo extraction replaces an original video link | Retain the original video record; generated motion files may still be cleaned up | Standard Immich behavior |
| Import new eligible media, scan libraries and process metadata | Available | Available |
| Explicit deletion, trash restoration and manual trash emptying | Available | Available |

### Recommended use with external storage

Keep protection enabled, mount the original media read-only and add the mounted directory as an external library. Enable periodic scanning if new files should be discovered automatically. Library watching is optional and remains experimental; remote filesystem changes may not produce reliable watcher events.

If the storage becomes temporarily unavailable, the patched automatic removal paths retain existing records rather than treating missing originals as intentional deletions. The original files must become accessible again before Immich can serve them.

### Scope and limitations

- The switch is not a backup or a general prohibition on deletion. Explicit deletion and library deletion remain available.
- Scheduled trash expiration is disabled globally, not just for external libraries. Empty the trash manually when appropriate.
- Missing files may remain visible until manual cleanup. Renamed or moved files may be imported again.
- The setting does not cancel already queued deletion jobs or restore previously removed assets.
- Turning protection off restores the standard Immich behavior.
- The read-only SSHFS mount is a separate optional feature. Protection also works with other external library storage arrangements.

## Installation and updates

Run on the Proxmox VE host:

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/Tooelite/immich-community-installer/main/ct/immich.sh)"
```

Use `update` inside the Immich container. The generated update entrypoint is intended to load this fork's Immich script while continuing to use the unchanged Community Scripts core. To inspect its configured origin without running an update:

```bash
cat "$(command -v update)"
```

The script URL should point to `https://raw.githubusercontent.com/Tooelite/immich-community-installer/main`.

Installation and updates check whether the installer fork is behind Community Scripts. If it is behind or the check fails, continuing requires explicit confirmation. The installer does not synchronize the fork.

For unprivileged Immich LXC installations, nesting must be enabled for Redis user namespacing. If the selected settings disable nesting, the installer asks to enable it or aborts before container creation.

## Optional SSHFS support

Choose whether to enable SSHFS support before the Community Scripts installation menu. This preselects Yes for FUSE in Advanced Install. If the final container settings disable FUSE (including saved defaults), SSHFS setup is skipped with a warning. Otherwise `fuse3`, `sshfs` and `openssh-client` are installed.

- **Prepare only:** Answer No to configuring the SSHFS connection now. No connection details or keys are required, and no mount is configured.
- **Configure now:** Answer Yes to configure a read-only mount at `/mnt/immich-library`. The installer asks for the storage hostname (or IPv4 address), SSH username and absolute remote path without spaces.

If SSHFS support is declined, no SSHFS packages or mount are configured; existing Community Scripts FUSE settings are unchanged.

### Configure during installation

Use an existing key pair or choose to generate one during installation. To prepare your own key, run on the Proxmox host:

```bash
install -d -m 700 /run/immich-sshfs
ssh-keygen -t ed25519 -N '' -f /run/immich-sshfs/id_ed25519_immich
```

Alternatively place copies of your matching private and public keys at `/run/immich-sshfs/id_ed25519_immich` and `/run/immich-sshfs/id_ed25519_immich.pub`, with mode 600 on the private key. A key usable without a passphrase is required for unattended mounting. Existing files are not overwritten. If the pair is missing and key generation is declined, provide the files and run the installer again.

The key pair is copied into the new LXC at `/root/.ssh/id_ed25519_immich` and `/root/.ssh/id_ed25519_immich.pub`. The host staging directory under `/run` is temporary and survives installer retries until reboot. After verifying the LXC setup, remove the staging copies on the host with `rm -f /run/immich-sshfs/id_ed25519_immich /run/immich-sshfs/id_ed25519_immich.pub`. At the end of installation, optionally use `ssh-copy-id` to authorize the public key on the storage host. Skip this if the key is already authorized or if you manage authorization separately. The remote SSH account must have read access to the library.

If authorization or host-key verification is still pending, enter the LXC and complete it using standard SSH tools (replace `user@host` with your storage account):

```bash
# Optional: authorize the public key on the storage host.
ssh-copy-id -i /root/.ssh/id_ed25519_immich.pub user@host

# Verify the server fingerprint before accepting it; exit SFTP with 'bye'.
sftp -o IdentitiesOnly=yes -i /root/.ssh/id_ed25519_immich user@host
mount /mnt/immich-library
```

The installer creates a persistent `/etc/fstab` entry with strict SSH host-key verification. The read-only mount uses `allow_other` so Immich can read it; other local users can also access the mounted files. Use a dedicated storage account with appropriate read permissions. After the mount is active, add `/mnt/immich-library` in Immich as an external library.

### Configure later

For a prepared LXC, enter the container as root when the storage details are available. Use a matching existing key pair in `/root/.ssh/id_ed25519_immich` and `/root/.ssh/id_ed25519_immich.pub` (private key mode 600), or optionally generate one if neither file exists:

```bash
install -d -m 700 /root/.ssh
ssh-keygen -t ed25519 -N '' -f /root/.ssh/id_ed25519_immich
```

If needed, authorize the public key using `ssh-copy-id` as shown above. Verify the storage host fingerprint using the SFTP command above before accepting it. Create the local mount directory:

```bash
install -d -m 755 /mnt/immich-library
```

Add the following entry to `/etc/fstab` inside the LXC, replacing `user`, `host` and `/remote/photos`:

```fstab
user@host:/remote/photos /mnt/immich-library fuse.sshfs ro,_netdev,nofail,allow_other,IdentityFile=/root/.ssh/id_ed25519_immich,IdentitiesOnly=yes,BatchMode=yes,StrictHostKeyChecking=yes,ConnectTimeout=10 0 0
```

```bash
systemctl daemon-reload
mount /mnt/immich-library
mountpoint -q /mnt/immich-library
```

Once the mount is active, add the path as an external library in Immich. There is no need to run the installer again.

## Patches

The [Immich installer](ct/immich.sh) and [installation script](install/immich-install.sh) follow the upstream Community Scripts release selection. The fork does not maintain a separate Immich source repository or a modified Community Scripts core.

Each supported Immich release has a `patches/immich/X.Y.Z/patch.sh` file. The installer uses only the patch matching its selected release and aborts if it is missing or cannot be applied. The source patch is checked before application and applied before building the server and web application.

Current patch: [Immich v3.4.2](patches/immich/3.4.2/patch.sh). New releases require a corresponding version-specific patch reviewed against the upstream source.

---

## Original Community Scripts documentation

The following documentation describes the upstream project, not additional features maintained by this fork.

<div align="center">
  <a href=".github/assets/community-scripts.svg"><img src=".github/assets/community-scripts.png" width="112" height="112" alt="Community Scripts — Proxmox VE logo" /></a>
  <!-- Editable artwork: .github/assets/community-scripts.svg; PNG export: 512 × 512. -->

  <h1>Community Scripts — Proxmox VE</h1>
  <p><strong>One-command installations for services, containers and VMs on Proxmox VE</strong><br/>
  A community project — built on the foundation of <a href="https://github.com/tteck">@tteck</a>'s original work</p>

  <p>
    <a href="https://community-scripts.org"><img src="https://img.shields.io/badge/Website-community--scripts.org-4c9b3f?style=flat-square" alt="Website" /></a>
    <a href="https://discord.gg/3AnUqsXnmK"><img src="https://img.shields.io/badge/Discord-Join_us-7289da?style=flat-square&logo=discord&logoColor=white" alt="Discord" /></a>
    <a href="https://github.com/community-scripts/ProxmoxVE/stargazers"><img src="https://img.shields.io/github/stars/community-scripts/ProxmoxVE?style=flat-square&label=Stars&color=f5a623" alt="Stars" /></a>
    <a href="https://github.com/community-scripts/ProxmoxVE/blob/main/CHANGELOG.md"><img src="https://img.shields.io/badge/Changelog-view-6c5ce7?style=flat-square" alt="Changelog" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="License" /></a>
  </p>
</div>

---

## What is this?

**The canonical application scripts.** More than 700 of them, covering home
automation, media, networking, databases, monitoring, security and developer
tooling. Paste one command into your Proxmox shell and the container or VM is
built, configured and running.

A script only describes *what* to install. Creating the container, asking the
questions and handling the errors is the job of the shared engine in
[core](https://github.com/community-scripts/core), which every script loads at
start-up. The same scripts run unchanged on an Incus host through
[the Incus repository](https://github.com/community-scripts/Incus).

Ready-made commands for every application are on
[community-scripts.org](https://community-scripts.org).

---

## Getting started

1. Go to **[community-scripts.org](https://community-scripts.org)**
2. Search for the service you want — Home Assistant, Nginx Proxy Manager, Jellyfin
3. Copy the one-line install command from the script page
4. Open your **Proxmox shell** and paste it
5. Choose **Default** or **Advanced** and follow the prompts

Each script page lists what the container includes, the default resources and
the post-install notes.

> These commands run as root on your host. Every script is readable in this
> repository, and each script page links to its source — read it before you
> paste it, as you would with any installer.

---

## How scripts work

**Default** picks sensible resources and asks only what it has to. Most installs
finish in a few minutes.

**Advanced** hands you container settings, networking, storage backend and
application options before anything is created.

Every container gets an `update` command. Type it in the container console:

```bash
update
```

It updates the installed application and reaches settings that would otherwise
mean editing config files by hand. VM scripts have no built-in updater — use the
guest's own package manager.

---

## Requirements

| Component | Details |
| --------- | ------- |
| **Proxmox VE** | 8.0 – 8.4, or 9.0 – 9.3 |
| **Access** | Root shell on the Proxmox host |
| **Network** | Internet access during installation |

Virtual machine scripts need the same versions as containers.

---

## Repository map

| Repository | Contains |
| ---------- | -------- |
| [core](https://github.com/community-scripts/core) | The engine — container and VM creation, the wizard, error handling |
| **ProxmoxVE** (this repo) | Canonical application scripts, plus `tools/pve/`, `vm/` and `turnkey/` |
| [Incus](https://github.com/community-scripts/Incus) | The same scripts on an Incus host, plus Incus VMs and host tooling |
| [DevScripts](https://github.com/community-scripts/DevScripts) | Where new scripts are tested before they land here |

---

## Layout

| Folder | Contents |
| ------ | -------- |
| `ct/` | Application scripts — the command you paste |
| `install/` | What each script installs inside the container |
| `vm/` | Virtual machine scripts |
| `tools/pve/` | Host tooling: post-install, hardware passthrough, maintenance |
| `turnkey/` | TurnKey Linux appliance helper |

Application metadata — name, description, logo, tags — is managed on the website,
not in this repository. Use the **Report Issue** link on any script page to
request a change.

---

## Testing a fork or branch

Engine and scripts resolve independently, so either can point somewhere else.
Put the variable on the command itself — nothing needs exporting.

To run your own copy of the scripts:

```bash
COMMUNITY_SCRIPTS_URL=https://raw.githubusercontent.com/YOU/ProxmoxVE/my-branch \
  bash -c "$(curl -fsSL https://raw.githubusercontent.com/YOU/ProxmoxVE/my-branch/ct/debian.sh)"
```

A `ct/` script fetched with `curl` cannot tell the engine where it came from, so
without that variable it would look for its `install/` half upstream.

Only when you are changing the engine itself:

```bash
COMMUNITY_SCRIPTS_CORE_URL=https://raw.githubusercontent.com/YOU/core/my-branch \
  bash -c "$(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/ct/debian.sh)"
```

A local checkout of core wins over both — point at it with
`COMMUNITY_SCRIPTS_CORE_DIR`.

---

## Contributing

This project runs on community contributions. New scripts, fixes, bug reports —
all of it helps.

| I want to… | Go here |
| ---------- | ------- |
| Add a **new** script | [DevScripts](https://github.com/community-scripts/DevScripts) — new scripts are tested there first |
| Fix or improve an **existing** script | [Contributing Guidelines](CONTRIBUTING.md) — open a PR here |
| Change how containers are built | [core](https://github.com/community-scripts/core) |
| Report a bug or a broken script | [Issues](https://github.com/community-scripts/ProxmoxVE/issues) |
| Request a script or a feature | [Discussions](https://github.com/community-scripts/ProxmoxVE/discussions) |
| Report a security vulnerability | [Security Policy](SECURITY.md) |
| Ask a question | [Discord](https://discord.gg/3AnUqsXnmK) |

### Before you open a PR

- **New scripts go to [DevScripts](https://github.com/community-scripts/DevScripts), not here.** PRs adding new scripts to this repository will be closed.
- Keep a PR to one fix or one feature.
- A bug that also happens on Incus is an application or engine bug — say so in the report.
- Read the [Contributing Guidelines](CONTRIBUTING.md) before your first PR.

---

## Core Team

<table align="center">
  <tr>
    <td align="center">
      <a href="https://github.com/MickLesk">
        <img src="https://github.com/MickLesk.png" width="80" height="80" style="border-radius:50%" alt="MickLesk" /><br/>
        <sub><b>MickLesk</b></sub>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/michelroegl-brunner">
        <img src="https://github.com/michelroegl-brunner.png" width="80" height="80" style="border-radius:50%" alt="michelroegl-brunner" /><br/>
        <sub><b>michelroegl-brunner</b></sub>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/BramSuurdje">
        <img src="https://github.com/BramSuurdje.png" width="80" height="80" style="border-radius:50%" alt="BramSuurdje" /><br/>
        <sub><b>BramSuurdje</b></sub>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/CrazyWolf13">
        <img src="https://github.com/CrazyWolf13.png" width="80" height="80" style="border-radius:50%" alt="CrazyWolf13" /><br/>
        <sub><b>CrazyWolf13</b></sub>
      </a>
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="https://github.com/tremor021">
        <img src="https://github.com/tremor021.png" width="80" height="80" style="border-radius:50%" alt="tremor021" /><br/>
        <sub><b>tremor021</b></sub>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/vhsdream">
        <img src="https://github.com/vhsdream.png" width="80" height="80" style="border-radius:50%" alt="vhsdream" /><br/>
        <sub><b>vhsdream</b></sub>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/asylumexp">
        <img src="https://github.com/asylumexp.png" width="80" height="80" style="border-radius:50%" alt="asylumexp" /><br/>
        <sub><b>asylumexp</b></sub>
      </a>
    </td>
    <td></td>
  </tr>
</table>

---

## Project Activity

<p align="center">
  <img
    src="https://repobeats.axiom.co/api/embed/57edde03e00f88d739bdb5b844ff7d07dd079375.svg"
    alt="Repository activity"
    width="700"
  />
</p>

<p align="center">
  <a href="https://www.star-history.com/?repos=community-scripts%2FProxmoxVE&type=date&legend=top-left">
    <picture>
      <source
        media="(prefers-color-scheme: dark)"
        srcset="https://api.star-history.com/chart?repos=community-scripts/ProxmoxVE&type=date&theme=dark&legend=top-left&sealed_token=-lUy2KH6pJryUyLCbiWRwFz3ilXMDFVFHm0lJcqh-Hl5e0QNNKjINNcXzULhaZVpBugN_TDaxOawEAuzwBc5Sjqa2mCRw9K6TdCioKRDsS_qXUwhkLQSCMRSg1schCdl4rQD8qEj7PWBjin-fyHnDm7NnM6akZp59jndG7qV7PrvG8nLBgDIuuA-wAI3"
      />
      <source
        media="(prefers-color-scheme: light)"
        srcset="https://api.star-history.com/chart?repos=community-scripts/ProxmoxVE&type=date&legend=top-left&sealed_token=-lUy2KH6pJryUyLCbiWRwFz3ilXMDFVFHm0lJcqh-Hl5e0QNNKjINNcXzULhaZVpBugN_TDaxOawEAuzwBc5Sjqa2mCRw9K6TdCioKRDsS_qXUwhkLQSCMRSg1schCdl4rQD8qEj7PWBjin-fyHnDm7NnM6akZp59jndG7qV7PrvG8nLBgDIuuA-wAI3"
      />
      <img
        alt="Star History Chart"
        src="https://api.star-history.com/chart?repos=community-scripts/ProxmoxVE&type=date&legend=top-left&sealed_token=-lUy2KH6pJryUyLCbiWRwFz3ilXMDFVFHm0lJcqh-Hl5e0QNNKjINNcXzULhaZVpBugN_TDaxOawEAuzwBc5Sjqa2mCRw9K6TdCioKRDsS_qXUwhkLQSCMRSg1schCdl4rQD8qEj7PWBjin-fyHnDm7NnM6akZp59jndG7qV7PrvG8nLBgDIuuA-wAI3"
        width="700"
      />
    </picture>
  </a>
</p>

---

## Support the Project

This project is maintained by volunteers. Infrastructure costs come out of
pocket and the work happens in people's spare time.

**30% of all donations are forwarded directly to cancer research and hospice
care** — a cause that was important to tteck.

<div align="center">
  <a href="https://ko-fi.com/community_scripts">
    <img src="https://img.shields.io/badge/Support_on_Ko--fi-FF5F5F?style=for-the-badge&logo=ko-fi&logoColor=white" alt="Support on Ko-fi" />
  </a>
  &nbsp;
  <a href="https://community-scripts.org/donate">
    <img src="https://img.shields.io/badge/Donate-community--scripts.org%2Fdonate-4c9b3f?style=for-the-badge" alt="Donate via community-scripts.org" />
  </a>
</div>

---

## License

MIT — free to use, modify and redistribute, for personal and commercial
purposes. See [LICENSE](LICENSE).

---

<div align="center">
  <sub>Built on the foundation of <a href="https://github.com/tteck">tteck</a>'s original work · <a href="https://github.com/tteck/Proxmox">Original Repository</a></sub><br/>
  <sub>Maintained and expanded by the community · In memory of tteck</sub><br/>
  <sub><i>This is an independent community project. <b>Proxmox</b>® is a registered trademark of <a href="https://www.proxmox.com/en/about/company">Proxmox Server Solutions GmbH</a>.</i></sub>
</div>
