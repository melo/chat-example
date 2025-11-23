package My::WebsocketMgr;

use Mojo::Base 'Mojo::EventEmitter', -signatures;
use Mojo::UserAgent;
use Readonly;
use Sub::Name;

has 'log';

Readonly my $CHAT_PROTOCOL_ENDPOINT => '/chat/v1';


#############################
# Singleton & Lifecycle management

sub new ($class, @args) {
  state $singleton = $class->SUPER::new(@args);
  return $singleton;
}

sub start ($self, $app) {
  my $log = $self->log;
  my $r   = $app->routes;

  ## Setup some detault routes if someone points a browser at us...
  $r->any('/')->to(cb => sub ($c) { $c->render(text => 'This are not the droids you are looking for...') });

  ## Setup incoming server for connections
  $r->websocket($CHAT_PROTOCOL_ENDPOINT)->to(
    cb => sub ($c) {
      $c->inactivity_timeout(0);

      # Local register for active connections, so we can clean them up on stop
      $self->register($c);

      $self->log->debug('New websocket connection accepted');
      $self->emit(new_connection => $c);
    }
  );

  $self->{app} = $app;

  $log->info("WebsocketMgr started, all routes enabled, wss at $CHAT_PROTOCOL_ENDPOINT");

  return $self;
}

sub stop ($self) {
  $_->finish(1001 => 'Server shutting down') for $self->connections;
  delete $self->{app};

  return $self;
}


#############################
# Connection management

sub create_connection ($self, $host, $cb) {
  my $log = $self->log;
  my $ua  = $self->{app}->ua;
  $ua->inactivity_timeout(0);

## TODO: switch to emit() instead of $cb->()
  my $url = "$host$CHAT_PROTOCOL_ENDPOINT";
  $url = $host =~ m/127.0.0.1/ ? "ws://$url" : "wss://$url" unless $host =~ m/^wss?:\/\//;

  $log->debug("Creating websocket connection to '$url'");

  $ua->websocket(
    $url => sub ($ua, $tx) {
      return $cb->(undef, "err-" . Mojo::Util::dumper($tx->error)) if $tx->error;
      return $cb->(undef, 'websocket-handshake-failed') unless $tx->is_websocket;

      $self->register($tx);
      $cb->($tx);

      return;
    }
  );

  return $self;
}

sub register ($self, $tx) {
  my $conns = $self->{_connection_registry} //= {};

  $conns->{$tx} = $tx;
  $tx->on(
    finish => subname wsmgr_on_finish => sub ($tx, @rest) {
      $self->emit(connection_closed => $tx);
      delete $conns->{$tx};
    }
  );

  return $self;
}

sub connections ($self) {
  return values(($self->{_connection_registry} || {})->%*);
}

1;
