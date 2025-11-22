FROM melopt/perl-alt:perl-latest-runtime AS runtime_deps

WORKDIR /app

FROM runtime_deps AS builder

## We need build tools to install dependencies
RUN apt update                                                                \
  && apt upgrade -y                                                           \
  && apt install -y --no-install-recommends                                   \
  build-essential vim                                                         \
  && apt purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false \
  && rm -fr /var/cache/apt/* /var/lib/apt/lists/*

COPY cpanfile* .
RUN pdi-build-deps

FROM runtime_deps AS runtime

COPY --from=builder /deps/ /deps/

COPY . .
