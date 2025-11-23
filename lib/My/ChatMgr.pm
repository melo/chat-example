package My::ChatMgr;

use Mojo::Base 'Mojo::EventEmitter', -signatures;
use Session::Token;
use Sub::Name;

use My::Connection;

has 'is_running'  => 0;
has 'connections' => sub { {} };
has 'log';

state $tokens = Session::Token->new;


#############################
# Singleton factory and lifecycle management

sub new ($class, @args) {
  state $singleton = $class->SUPER::new(@args);
  return $singleton;
}

sub start ($self, $app, $conn_mgr, $cli_mgr) {
  Carp::croak('ChatMgr is already running') if $self->is_running;
  $self->is_running(1);

  $self->_subscribe($cli_mgr  => line           => sub ($cli, $line) { $self->process_cli_line($line) });
  $self->_subscribe($conn_mgr => new_connection => sub ($mgr, $handle) { $self->add_connection($handle) });

  $self->{cli_mgr}  = $cli_mgr;
  $self->{conn_mgr} = $conn_mgr;

  return $self;
}

sub stop ($self) {
  Carp::croak('ChatMgr is not running') unless $self->is_running;
  $self->is_running(0);

  $self->_unsubscribe_all();
  delete $self->{cli_mgr};
  delete $self->{conn_mgr};

  return $self;
}


#############################
# Connection management

sub add_connection ($self, $handle, $outbound_host = undef) {
  my $id   = $tokens->get;
  my $conn = My::Connection->new(
    id            => $id,
    handle        => $handle,
    outbound_host => $outbound_host,
    is_active     => 1,
  );

  $self->log->debug("Adding new connection with id '$id'");
  $self->emit('add_connection' => $conn);

  $self->connections->{$id} = $conn;
  $handle->on(
    json => subname add_conn_on_json => sub ($handle, $msg) {
      $self->process_incoming_message($conn, $msg);
    }
  );
  $handle->on(
    finish => subname add_conn_on_finish => sub ($handle, $code, $reason) {
      $self->remove_connection($conn, $code, $reason);
    }
  );

  if ($outbound_host) {
    $self->{cli_mgr}->draw_prompt("*** Connected to '$outbound_host' as '$id', start chatting!");
  }
  else {
    $self->{cli_mgr}->draw_prompt("*** Accepted Connection '$id', start chatting!");
  }

  return;
}

sub remove_connection ($self, $conn, $code, $reason //= '<no reason stated>') {
  my $id            = $conn->id;
  my $outbound_host = $conn->outbound_host;

  $self->log->info("Removing connection '$id', Code '$code', Reason '$reason'");
  $self->emit('remove_connection' => $conn, $code, $reason);

  delete $self->connections->{$id};

  $outbound_host = $outbound_host ? " to '$outbound_host' as " : ' ';
  $self->{cli_mgr}->draw_prompt("*** Connection$outbound_host'$id' ended with code $code: $reason");

  return;
}


#############################
# Message management

sub broadcast_message ($self, $msg, $filters = undef) {
  $msg = { msg => $msg } unless ref $msg;
  $self->log->debug("Broadcasting message '$msg->{msg}'"
      . (exists $msg->{from} ? " from '$msg->{from}'"                          : '')
      . (defined $filters    ? " with filters " . Mojo::Util::dumper($filters) : ''));

  my $count = 0;
  for my $conn (values $self->connections->%*) {
    next if $filters and not $conn->matches($filters);

    $conn->send($msg);
    $count++;
  }

  return $count;
}


#############################
# Incoming message dispatch

sub process_cli_line ($self, $line) {
  $self->log->info('Processing CLI line: ' . $line);

  if (my ($cmd, $args) = $line =~ /^\s*\/(\w+)(?:\s+(.*?))?\s*$/) {
    if ($cmd eq 'c') {    ## Connect command: should update a pending list
      $self->{cli_mgr}->draw_prompt("*** Start connection to host: '$args'");
      $self->{conn_mgr}->create_connection(
        $args => sub ($handle, $err = undef) {
          return $self->{cli_mgr}->draw_prompt("*** Connection to '$args' failed: $err") if $err;
          return $self->add_connection($handle, $args);
        }
      );
    }
    else { $self->log->warn('Unknown CLI slash command: ' . $line) }
    return;
  }

  my $count = $self->broadcast_message($line);
  $self->{cli_mgr}->draw_prompt("** you said to $count connections: $line");
  $self->log->debug("Broadcasted message to $count connections");

  return;
}

sub process_incoming_message ($self, $conn, $msg) {
  $self->log->info("Received message from connection '" . $conn->id . "': " . Mojo::Util::dumper($msg));

  if (my $text = $msg->{msg}) {
    my $from = $msg->{from} || $conn->id;
    $self->{cli_mgr}->draw_prompt("** received from '$from': $text");
    $self->broadcast_message({ msg => $text, from => $conn->id }, { source_id => $conn->id });
  }
  else {
    $self->log->warn("Unknown message format from connection '" . $conn->id . "': " . Mojo::Util::dumper($msg));
  }


  return;
}

#############################
# Handle susbsriptions and cleanup

sub _subscribe ($self, $source, $event, $cb) {
  my $subs = $self->{_subs} ||= [];
  push $subs->@* => {
    source => $source,
    event  => $event,
    cb     => $source->on($event => $cb),
  };
  return $self;
}

sub _unsubscribe_all ($self) {
  my $subs = delete $self->{_subs} || [];

  for my $sub ($subs->@*) {
    $sub->{source}->unsubscribe($sub->{event}, $sub->{cb});
  }

  return $self;
}
1;
