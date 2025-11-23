package My::Connection;

use Mojo::Base -base, -signatures;
use Carp ();

has 'id';
has 'handle';
has 'outbound_host';
has 'is_active' => 0;

## no critic(ProhibitBuiltinHomonyms)
sub send ($self, $msg) {
  Carp::croak('Connection is not active') unless $self->is_active;
  return $self->handle->send({ json => $msg });
}

sub matches ($self, $filters) {
  my $match = 1;
  return $match unless $filters;

  for my ($k, $v) ($filters->%*) {
    if   ($k eq 'source_id') { $match = 0 if $self->{id} eq $v }
    else                     { $match = 0 if not exists $self->{$k} or $self->{$k} ne $v }

    last unless $match;
  }

  return $match;
}


1;
