FROM melopt/perl-alt:perl-latest-runtime AS runtime_deps

WORKDIR /app

## Helpers to our runtime
RUN apt update                                                                \
  && apt upgrade -y                                                           \
  && apt install -y --no-install-recommends                                   \
  vim procps lsof                                                             \
  && apt purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false \
  && rm -fr /var/cache/apt/* /var/lib/apt/lists/*


FROM runtime_deps AS builder

## We need build tools to install dependencies
RUN apt update                                                                \
  && apt install -y --no-install-recommends                                   \
  build-essential                                                             \
  && apt purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false \
  && rm -fr /var/cache/apt/* /var/lib/apt/lists/*

COPY cpanfile* .mojo-command-daemon.patch /app/
RUN pdi-build-deps                                \
  && cd /deps/local/lib/perl5/Mojolicious/Command \
  && patch -p0 < /app/.mojo-command-daemon.patch


FROM runtime_deps AS runtime

COPY --from=builder /deps/ /deps/

COPY . .
