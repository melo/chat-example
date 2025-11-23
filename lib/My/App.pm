package My::App;
use Mojo::Base 'Mojolicious', -signatures;
use Session::Token;

use My::CLIMgr;
use My::ChatMgr;
use My::WebsocketMgr;

sub startup ($self) {
  my $log = $self->app->log;
  $log->level($ENV{MOJO_LOG_LEVEL}) if $ENV{MOJO_LOG_LEVEL};
  $log->info('Starting My::App application');

  ## Create our singletons
  state $cli_mgr  = My::CLIMgr->new(log => $log);
  state $conn_mgr = My::WebsocketMgr->new(log => $log);
  state $chat_mgr = My::ChatMgr->new(log => $log);

  $cli_mgr->start($self);
  $conn_mgr->start($self);
  $chat_mgr->start($self, $conn_mgr, $cli_mgr);

  $cli_mgr->on(
    stopped => sub {
      $log->info('Shutting down My::App application per CLI request');
      $chat_mgr->stop;
      $conn_mgr->stop;
      kill('TERM', $$);
    }
  );

  $self->secrets(['We dont care about sessions on this app... really']);

  return;
}

1;
