dependencies="$SEMAPHORE_AGENT_MACHINE_OS_IMAGE-$(checksum app/mix.lock)-$(checksum app/mix.exs)"
export APP_BUILD_KEY="app-build-v3-$dependencies"

# The first parent of a PR merge is its base on main. Try older main builds
# too, since cache promotion may still be running for the last few merges.
# Mix checks source digests even when restoring an older build.
keys=$(git rev-list --first-parent --skip=1 --max-count=5 HEAD | sed "s/^/$APP_BUILD_KEY-/" | paste -sd, -)
cache restore "${keys:+$keys,}$APP_BUILD_KEY,app-build-v2-$dependencies"
