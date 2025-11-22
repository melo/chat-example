#!/usr/bin/env perl

use Mojolicious::Lite -signatures;

use My::CLI;

local $| = 1;
my $loop = Mojo::IOLoop->singleton;

my $cli = My::CLI->new(ioloop => $loop);
$cli->on(line    => sub ($cli, $line) { $cli->draw_prompt("[you said] $line") });
$cli->on(stopped => sub { say "[cln] connection terminated" });
$cli->start;

my $id = $loop->recurring(2 => sub { $cli->draw_prompt('[cln] Heartbeat received...') });
$cli->on(stopped => sub { $loop->remove($id) });

$loop->start;
