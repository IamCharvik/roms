#!/bin/bash
set -e

# GarudaOS build for gemstone, plus upload of the final zip to GoFile.
# Just run this on any decent linux server in a tmux session, it syncs
# everything, builds the ROM and uploads the zip at the end.

DEVICE=gemstone
ROM_BRANCH=lineage-24.0
MANIFEST_URL=https://github.com/LineageOS/android.git
LOCAL_MANIFEST_URL=https://github.com/IamCharvik/local_mf.git
LOCAL_MANIFEST_BRANCH=main
WORKDIR=~/garudaos

mkdir -p "$WORKDIR"
cd "$WORKDIR" || exit 1

rm -rf .repo/local_manifests/

# LineageOS manifest (Android 17), shallow sync like always
repo init -u "$MANIFEST_URL" -b "$ROM_BRANCH" --git-lfs --depth=1
echo "Repo init done"

# Our local manifests on top of it
git clone -b "$LOCAL_MANIFEST_BRANCH" "$LOCAL_MANIFEST_URL" .repo/local_manifests
echo "Local manifest done"

# No -j flag, let repo use all cores. Retry once if the sync flakes out.
repo sync --force-sync --no-clone-bundle --no-tags || repo sync --force-sync --no-clone-bundle --no-tags

# Pull any LFS files so prebuilts don't come out corrupt
repo forall -c 'git lfs pull'

export BUILD_USERNAME=elija
export BUILD_HOSTNAME=$(hostname)
export TZ="Asia/Kolkata"

source build/envsetup.sh

# user build (signed with the keys from the manifest)
breakfast "$DEVICE" user

# Fast clean is enough, full clean just wastes time
mka installclean

mka bacon

echo "Done:"
ls -lh out/target/product/$DEVICE/*.zip
sha256sum out/target/product/$DEVICE/*.zip

# Upload the zip to GoFile so it can be downloaded after the session ends.
# If this server has its own upload tool instead, replace this block with it.
echo "Uploading to GoFile..."
SERVER=$(curl -fsSL https://api.gofile.io/servers | python3 -c "import sys, json; print(json.load(sys.stdin)['data']['servers'][0]['name'])")
for zip in out/target/product/$DEVICE/*.zip; do
    echo "Uploading $zip ..."
    curl --progress-bar -F "file=@$zip" "https://$SERVER.gofile.io/contents/uploadfile" | python3 -c "
import sys, json
d = json.load(sys.stdin)
if d.get('status') == 'ok':
    print('Download:', d['data']['downloadPage'])
else:
    print('Upload failed:', d)
" || echo "Upload failed for $zip (zip is still in out/target/product/$DEVICE/)"
done
