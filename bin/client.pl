#!/usr/bin/env perl

use Mojolicious::Commands;
use IO::Interactive;

local $ENV{MOJO_MODE}      = $ENV{MOJO_MODE}      || 'production';
local $ENV{MOJO_LOG_LEVEL} = $ENV{MOJO_LOG_LEVEL} || 'warn';
local $ENV{MOJO_LOG_COLOR} = IO::Interactive::is_interactive() ? 1 : 0;
local $|                   = 1;
local @ARGV                = @ARGV ? @ARGV : ('daemon', '--silent');

Mojolicious::Commands->start_app('My::App');
