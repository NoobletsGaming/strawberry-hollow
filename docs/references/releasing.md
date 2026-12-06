# Build and release Strawberry Hollow

The official game repository publishes a Windows x64 ZIP and an Android arm64 test APK from version tags. The ZIP holds the executable, its PCK and build metadata. The Android package uses the project's test preset and a persistent CI signing key. Earlier APKs signed with a different key require a separate uninstall before installing the CI package.

## Try a build

In GitHub Actions, run **Build and release** manually on main and enter a version such as `v0.1.0`. Open the run and download its artifact to try both packages and check SHA256SUMS. This produces a build for review. [Official repository Actions](https://github.com/NoobletsGaming/strawberry-hollow/actions)

## Publish a version

Choose a commit already pushed to official main, then create and push an annotated tag. Substitute the version you want to release below.

```sh
git tag -a v0.1.0 -m "Strawberry Hollow v0.1.0" <commit>
git push origin refs/tags/v0.1.0
```

Tags such as v0.1.0-rc.1 create GitHub prereleases. GitHub publishes the release after the game checks and both packages pass. If a run fails, inspect its logs and rerun the failed job. If the code needs fixing, push the fix and choose a new version tag. [Official releases](https://github.com/NoobletsGaming/strawberry-hollow/releases)

## Maintain the Android signer

Keep the same CI test keystore for updates to the Android package. Its encoded contents, alias and password are stored in the repo's Actions secrets under ANDROID_DEBUG_KEYSTORE_BASE64, ANDROID_DEBUG_KEYSTORE_USER and ANDROID_DEBUG_KEYSTORE_PASSWORD. The workflow has read access while building and release write access only in the publish job.
