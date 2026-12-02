# Connecting nOS updates to GitHub

Installed nOS looks for new nOS programs in the newest release of one public GitHub repository.
The build signs every package with nOS's own key, and installed nOS refuses anything that key didn't sign.
So even if someone got into the repository, they couldn't push changes onto your computer.

You do steps 1 to 3 once. After that, I publish each new build.

## 1. Make the repository

1. Sign in at https://github.com.
2. Click **+** (top right), then **New repository**.
3. **Repository name:** `nos` (any name works).
4. Pick **Public**. Installed nOS downloads without a password, and only public repositories allow that.
5. Tick **Add a README file**, so the repository isn't empty.
6. Click **Create repository**.

Its address is `https://github.com/YOUR-NAME/nos`. The part after `github.com/` (`YOUR-NAME/nos`) is what I need.

## 2. Let the build computer publish to it

The build runs in the `nos-build` WSL system, so it signs in there. Run this in PowerShell:

```powershell
wsl -d nos-build -u root -- gh auth login --hostname github.com --git-protocol https --web
```

It shows a one-time code and opens github.com in your browser. Paste the code there and click **Authorize**.
If no browser opens, go to https://github.com/login/device yourself.

That sign-in lets the build computer change any of your repositories.
To limit it to this one repository instead, make a token:

1. Open https://github.com/settings/personal-access-tokens/new.
2. **Repository access:** Only select repositories, then pick `nos`.
3. **Permissions, Repository:** Contents, set to **Read and write**.
4. Click **Generate token**, then copy it.
5. Run this, then paste the token and press Enter:

```powershell
wsl -d nos-build -u root -- gh auth login --hostname github.com --with-token
```

To check that it worked:

```powershell
wsl -d nos-build -u root -- gh auth status
```

## 3. Tell me the name

Tell me `YOUR-NAME/nos`, and I'll put it in `build/release.conf`, rebuild, and publish the first release.
Or set it yourself in `build/release.conf`:

```
GITHUB_REPO="YOUR-NAME/nos"
```

## After that

- **Publishing a build:** after `build-iso.sh`, run `build/publish.sh` (as root in nos-build). It uploads the signed packages as a new release.
- **The ISO isn't uploaded.** It's 2.3 GB, and GitHub allows up to 2 GB per file. Releases carry only the packages (about 30 MB).
- **Installs made before this:** an nOS installed earlier doesn't know the address yet. Give it the first image built after step 3 once, with **Smart Update › From an nOS image**. From then on it finds GitHub by itself.
- **Back up the signing key.** It's `D:\nOS\keys\nos-signing-secret.asc`. Copy it somewhere safe, like a password manager or a USB stick you keep. Never upload it.
  If it's lost, installed nOS can't take new builds until it's given a new key by hand.
- **To disconnect:** delete the repository, or empty `GITHUB_REPO`. Installed nOS then just finds nothing new.
