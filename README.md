# Trezarcoin container

[![Image build](https://github.com/arqop/docker-trezarcoin/actions/workflows/publish.yml/badge.svg)](https://github.com/arqop/docker-trezarcoin/actions/workflows/publish.yml)

This repository builds Trezarcoin v2.1.3.0 from a pinned upstream source commit and publishes `ghcr.io/arqop/trezarcoin`. The image targets Linux amd64, includes `trezarcoind` and `trezarcoin-cli`, and runs as UID/GID 10001 with `/home/trezarcoin` as its home directory.

The image compiles upstream commit `b9406c47cc0797b7bc5e4465660b822e47315bd0` from the `v2.1.3.0` release. It verifies the source archive SHA-256 and builds the Berkeley DB 4.8.30.NC wallet library from its checksum-pinned upstream archive. The Ubuntu 16.04 builder supports this legacy dependency set; the runtime is Debian Bookworm.

## Configure and run

Create the persistent data directory and config before starting:

```sh
install -d -m 0700 trezarcoin-data
cp trezarcoin.conf.example trezarcoin-data/trezarcoin.conf
# Replace rpcuser and rpcpassword with unique, long values.
chmod 0600 trezarcoin-data/trezarcoin.conf
sudo chown -R 10001:10001 trezarcoin-data
```

Then run `docker compose up -d`. The sample publishes only mainnet P2P TCP 17298. RPC TCP 17299 is private and bound to loopback for the local healthcheck. Mining and staking generation are disabled.

Keep the complete `trezarcoin-data` directory, including `wallet.dat`, config, blocks, and chainstate, when replacing the container. Back it up before changing daemon versions or moving data.

## License

The container materials are MIT licensed. The upstream Trezarcoin license is included separately at `licenses/upstream-COPYING`.
