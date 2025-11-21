FROM melopt/perl-alt:perl-latest-runtime

WORKDIR /app

COPY cpanfile* .
RUN pdi-build-deps

COPY bin/ bin/
