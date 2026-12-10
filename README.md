# WSL dev setup (Ubuntu 26.04)

Companion notes for `setup-wsl-dev.sh` and its Ansible playbook `setup-wsl-dev.yml`: what they install, whether each install follows the tool's official instructions, how each tool gets updated, and what you still do yourself.

## Usage

```bash
bash setup-wsl-dev.sh                 # every step
bash setup-wsl-dev.sh node just       # only selected steps
exec bash                             # reload your shell afterwards
```

Steps, in order: `base node pnpm typescript uv just ansible playbook sdkman`

Run it as your normal user from your Linux home directory (`~`), not from `/mnt/c`. It asks for your sudo password at the start, and Ansible asks once more ("BECOME password") in the `playbook` step. Every step can be rerun safely. If a step fails, the script continues and lists the failed steps at the end.

### The playbook

The `playbook` step runs `setup-wsl-dev.yml`, which installs ripgrep, .NET, age, SOPS, hcloud, the AWS CLI and Terraform. Each tool has its own tag, so you can run the playbook directly for just some of them:

```bash
ansible-playbook -i localhost, -K setup-wsl-dev.yml                    # all seven
ansible-playbook -i localhost, -K setup-wsl-dev.yml --tags sops,hcloud # only these
```

Unlike the bash steps, the playbook stops at the first failed task. Fix the cause and rerun it; tasks that already finished report `ok`.

## Tool matrix

| Tool | How it's installed | Official method? | How it updates |
|---|---|---|---|
| Base tools (curl, git, zip, build-essential…) | `apt install` (script) | Standard Ubuntu packages | `sudo apt upgrade` |
| [ripgrep](https://github.com/BurntSushi/ripgrep#installation) | `apt` (playbook) | Yes | `sudo apt upgrade` |
| [.NET SDK 10](https://learn.microsoft.com/dotnet/core/install/linux-ubuntu-install) | `apt`, `dotnet-sdk-10.0` from Ubuntu's feed (playbook) | Yes | `sudo apt upgrade` |
| [Terraform](https://developer.hashicorp.com/terraform/install) | HashiCorp's apt repo (playbook) | Yes, plus a fallback if the repo doesn't support your Ubuntu codename yet. The signing key is stored as the `.asc` file HashiCorp serves instead of being run through `gpg --dearmor` | `sudo apt upgrade` |
| [hcloud](https://github.com/hetznercloud/cli/blob/main/docs/tutorials/setup-hcloud-cli.md) | The binary from Hetzner's documented release tarball, unpacked into `/usr/local/bin` (playbook) | Yes, with Ansible's `unarchive` doing the download and `tar` | Rerun the playbook (`--tags hcloud`) |
| [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | AWS's documented installer (`awscli-exe-linux-<arch>.zip`, then `./aws/install`) (playbook) | Yes | Rerun the playbook (`--tags aws`) |
| [age](https://github.com/FiloSottile/age#installation) | `apt` (playbook) | Yes | `sudo apt upgrade` |
| [SOPS](https://github.com/getsops/sops/releases) | The release binary `sops-<version>.linux.<arch>` into `/usr/local/bin/sops`, checked against the release's `checksums.txt` (playbook) | Yes, except it looks up the newest release, and Ansible's `get_url` does the download and checksum | Rerun the playbook (`--tags sops`) |
| [SDKMAN](https://sdkman.io/install) | `curl -s "https://get.sdkman.io" \| bash` | Yes | Updates itself, or `sdk selfupdate` |
| [nvm](https://github.com/nvm-sh/nvm#installing-and-updating) + Node LTS | nvm's `install.sh`, then `nvm install --lts` | Yes, except the script looks up the newest nvm version instead of using the README's fixed one | Node: `nvm install --lts`. nvm: rerun its install script |
| [pnpm](https://pnpm.io/installation) | `get.pnpm.io` standalone script | Yes | `pnpm self-update` |
| [TypeScript](https://www.typescriptlang.org/download) | `pnpm add -g typescript` | Documented, but TypeScript recommends per-project installs. Global is a deliberate choice for convenience | `pnpm update -g` |
| [uv](https://docs.astral.sh/uv/getting-started/installation/) + Python | `astral.sh/uv` installer, then `uv python install` | Yes | `uv self update` |
| [just](https://github.com/casey/just#installation) | `uv tool install rust-just` | Yes | `uv tool upgrade --all` |
| [Ansible](https://docs.ansible.com/ansible/latest/installation_guide/index.html) | `uv tool install` on uv's own Python 3.14 (`--managed-python`), including ansible-core's commands | No (Ansible documents pipx and its PPA). uv is a deliberate choice | `uv tool upgrade --all` |

## Installed by the script

- **Node:** the current LTS, via nvm, set as the default. Install other versions with `nvm install <version>`.
- **Python:** the newest version, via uv. Add others with `uv python install 3.x`. Ansible gets its own uv-managed Python 3.14, the newest version ansible-core supports.
- **Ansible's Python:** Ansible and the playbook's modules run on that uv-managed Python, never Ubuntu's `/usr/bin/python3`. The one exception is the `apt` module: it switches to `/usr/bin/python3`, because the `python3-apt` library it needs is only available as an Ubuntu package.
- **Ansible collections:** the full `ansible` package includes the `hetzner.hcloud` collection. The script adds `requests` and `python-dateutil`, which that collection lists as its requirements.

## You install these yourself

- **Java:** `sdk list java`, then `sdk install java <identifier>`.
- **Maven:** `sdk install maven`, or `sudo apt install maven` if you want it updated by apt.
- **Spring Boot CLI (optional):** `sdk install springboot`. Projects don't need it: Maven downloads Spring for each project, and [start.spring.io](https://start.spring.io) generates new projects.
- **TypeScript per project:** `pnpm add -D typescript`, so builds don't depend on whatever global version is installed.

## One-time setup the script doesn't do

- **Connect hcloud to your Hetzner project:** run `hcloud context create <name>` and paste an API token.
- **Connect the AWS CLI to your account:** run `aws configure sso` if your account uses IAM Identity Center, otherwise `aws configure` and paste an access key.
- **Create an SSH key inside WSL:** `ssh-keygen -t ed25519`. Don't link to your Windows `.ssh` folder; files on `/mnt/c` show up with loose permissions, and SSH refuses those keys.
- **Docker:** not included. Install it separately if you want local containers.

## Agent skills

The script doesn't install these. They're plugins for Claude Code and Antigravity (`agy`), installed once per machine at user scope. First install [CannyBoiz/skills](https://github.com/CannyBoiz/skills), my own skills, using the commands in its README. Then add these open-source companion skills. They aren't shipped inside `cannyboiz`: each one installs and updates from its own repo.

- [mattpocock/skills](https://github.com/mattpocock/skills): grilling, specs, tickets, `/implement`, `tdd`, code review. **`cannyboiz-eval-first` needs it.**
- [DietrichGebert/ponytail](https://github.com/DietrichGebert/ponytail): the smallest change that fully solves the task.
- [blader/humanizer](https://github.com/blader/humanizer): rewrites AI-sounding prose.
- [pbakaus/impeccable](https://github.com/pbakaus/impeccable): designs and critiques frontends.
- [jakubkrehel/skills](https://github.com/jakubkrehel/skills): reviews and refines interfaces (the `better-*` skills).
- [emilkowalski/skills](https://github.com/emilkowalski/skills): animation and motion.

Where a companion and a `cannyboiz` skill disagree, `cannyboiz` wins: it sets the conventions, and companions set the workflow.

Every companion installs as a plugin on both tools, so none needs `npx`, even where its README leads with it.

### Claude Code

```bash
claude plugin marketplace add mattpocock/skills
claude plugin marketplace add DietrichGebert/ponytail
claude plugin marketplace add blader/humanizer
claude plugin marketplace add pbakaus/impeccable
claude plugin marketplace add jakubkrehel/skills
claude plugin marketplace add emilkowalski/skills

claude plugin install mattpocock-skills@mattpocock
claude plugin install ponytail@ponytail
claude plugin install humanizer@humanizer
claude plugin install impeccable@impeccable
claude plugin install interfaces@interfaces
claude plugin install emil@emilkowalski
```

To update, run `claude plugin marketplace update`, then `claude plugin update` with each plugin's id from the list above. Restart Claude Code to apply.

### Antigravity (`agy`)

```bash
agy plugin install https://github.com/mattpocock/skills
agy plugin install https://github.com/DietrichGebert/ponytail
agy plugin install https://github.com/blader/humanizer
agy plugin install https://github.com/pbakaus/impeccable
agy plugin install https://github.com/jakubkrehel/skills
agy plugin install https://github.com/emilkowalski/skills
```

agy converts the Claude Code plugins as it installs them. To update, rerun the same commands. Both Matt's and Emil's plugins have a skill named `prototype`, so in agy, say which plugin's you mean.

### Frontend workflow

Build a UI in three stages, and start each one by naming its skill, since these companions' triggers overlap:

1. **Find the design**: `/impeccable`.
2. **Refine it**: `better-interface` reviews the result, then the `better-*` skills its report names fix it.
3. **Bring it to life**: `find-animation-opportunities` proposes the motion, then `animate` builds it.

## Good to know

- **Ubuntu packages keep the same version.** ripgrep and .NET get security and bug fixes through `apt upgrade`, but stay on the same major/minor version for as long as you're on 26.04. Terraform is different: HashiCorp's repo ships every new release.
- **.NET 11.** Microsoft's support table for 26.04 lists only .NET 10 in Ubuntu's built-in feed. When .NET 11 comes out, check that page for how to get it on 26.04. Don't mix .NET packages from Ubuntu's and Microsoft's feeds.
- **.NET global tools.** Ubuntu's .NET package adds `~/.dotnet/tools` to your PATH, so `dotnet tool install -g` works without extra setup.
- **nvm globals.** Global npm packages are tied to each Node version, so switching versions with nvm hides them. pnpm and the global TypeScript aren't affected because pnpm is installed separately from Node.
- **hcloud, the AWS CLI and SOPS** are the only tools that need the playbook to update. None has an apt repo or a self-update command, so rerunning the playbook downloads the latest release. Hetzner documents x86_64 only, so on aarch64 the playbook skips hcloud; AWS and SOPS work on both.
- **SOPS verification.** The playbook checks the binary's SHA-256 against the release's `checksums.txt`. It skips the release notes' optional cosign check of that file's signature, since cosign isn't installed.
- **AWS CLI location.** It installs to `/usr/local/aws-cli`, with `aws` and `aws_completer` linked into `/usr/local/bin`. Each update keeps the previous version's folder under `/usr/local/aws-cli/v2`; old ones can be deleted.
- **SDKMAN's lines in `.bashrc`** must stay at the end of the file. The script runs the SDKMAN step last for that reason. If other lines end up after them, move SDKMAN's three lines (the comment, `export SDKMAN_DIR`, and the `source` line) back to the bottom.
- **Keep projects in `~`, not `/mnt/c`.** Builds are much slower across the Windows boundary, and Ansible ignores an `ansible.cfg` in a world-writable folder, which every `/mnt/c` folder is.
- **Windows tools on your PATH.** WSL adds your Windows PATH to the end of yours. If Node, Java or .NET is also installed on Windows, check with `which <tool>` that you get the Linux version. The script's version summary warns when a tool resolves to `/mnt/c/...`.

## What the script adds beyond official instructions

These parts are the script's and playbook's own and don't change how any tool is installed:

- the step runner, failure summary and end-of-run version check
- cleanup of `just` installs made by earlier versions of the script
- the Terraform codename fallback
- the nvm and SOPS newest-version lookups
- running AWS's installer from a temporary folder
- always running AWS's update command (`--update`), which also does a first install

The Terraform tab-completion line the playbook adds to `.bashrc` is the same line `terraform -install-autocomplete` writes. The hcloud completion line is the one Hetzner's docs say to add, and the AWS completion line is the one from AWS's command-completion page. Each sits between `# >>> name >>>` and `# <<< name <<<` marker lines, so reruns update it in place instead of adding it again. just's completion isn't in `.bashrc`: the script writes it to `~/.local/share/bash-completion/completions/just`, the location just's README recommends.
