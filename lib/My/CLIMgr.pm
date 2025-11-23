package My::CLIMgr;

use Mojo::Base 'Mojo::EventEmitter', -signatures;
use Carp ();
use Mojo::IOLoop;
use Readonly;
use Term::ReadKey;

has 'is_running'     => 0;
has 'pending'        => '';
has 'prompt'         => '> ';
has 'status'         => '';
has 'handle'         => sub { \*STDIN };
has 'terminate_cmds' => sub { [qw(exit quit)] };
has 'ioloop'         => sub { Mojo::IOLoop->singleton };
has 'log';

Readonly my $CTRL_C             => 3;
Readonly my $CTRL_D             => 4;
Readonly my $NEW_LINE           => 10;
Readonly my $ESCAPE             => 27;
Readonly my $BACKSPACE          => 127;
Readonly my $CLEAR_REST_OF_LINE => "\033[K";    # ANSI escape code to clear rest of line


#############################
# Terminal setup and teardown

sub _term_setup ($self, $mode) {
  state $enabled = 0;

  $self->log->debug("Setup terminal mode to '$mode'") if ref $self;
  if ($mode eq 'enable') {
    ReadMode $enabled = 4 unless $enabled;
    return $enabled;
  }
  elsif ($mode eq 'disable') {
    ReadMode $enabled = 0 if $enabled;
    return $enabled;
  }
  elsif ($mode eq 'off') {
    ReadMode $enabled = 0;
    return $enabled;
  }

  Carp::croak "Unknown terminal setup mode: $mode";
}
END { __PACKAGE__->_term_setup('off') }


#############################
# Prompt stuff

sub draw_prompt ($self, @lines_before) {
  print "\r$_$CLEAR_REST_OF_LINE\n" for @lines_before;
  return unless $self->{is_running};

  print "\r" unless @lines_before;
  print $self->status, $self->prompt, $self->pending, $CLEAR_REST_OF_LINE;

  return;
}


#############################
# STDIN/STDOUT-based CLI
# no critic (ValuesAndExpressions::ProhibitCommaSeparatedStatements)

sub start ($self, $app) {
  Carp::croak 'CLI is already running' if $self->{is_running};
  $self->{is_running} = 1;

  $self->{pending} = '';           ## Reset pending input
  $self->_term_setup('enable');    ## Setup terminal

  ## Handle input
  my $handle  = $self->handle;            ## IMPORTANT: must be copied before _term_setup()
  my $reactor = $self->ioloop->reactor;
  $reactor->io(
    $handle => sub ($reactor, $writable) {
      return if $writable;
      sysread($handle, my $input, 4096);    ## TODO: deal with eof

      ## EOF or other errors, just end it
      return $self->stop unless defined $input;

      ## TODO: needs improvement, to deal with multi-byte chars, etc.
      for my $char (split(m//, $input)) {
        my $code = ord($char);

        return $self->stop if $code == $CTRL_C || $code == $CTRL_D;
        last               if $code eq $ESCAPE;

        if ($code eq $BACKSPACE) { substr($self->{pending}, -1, 1, ''); next }    # Handle backspace
        if ($code eq $NEW_LINE) {                                                 # Check for completed lines
          my $line = $self->{pending};
          $self->{pending} = '';
          next unless length $line;

          $self->emit(line => $line);
          $self->draw_prompt();
          next;
        }

        $self->{pending} .= $char;
      }

      $self->draw_prompt();
      $self->emit(input => $input);
    }
  );

  # Watch only for readable events
  $reactor->watch($handle, 1, 0);

  $self->draw_prompt('** Ready to receive input');    ## Draw initial prompt

  $self->log->info('CLIManager started...');
  return $self;
}

sub stop ($self) {
  print "\r$CLEAR_REST_OF_LINE";                      ## clear prompt line

  $self->{is_running} = 0;
  $self->_term_setup('disable');
  $self->ioloop->reactor->remove($self->handle);
  $self->emit('stopped');

  return $self;
}

1;
