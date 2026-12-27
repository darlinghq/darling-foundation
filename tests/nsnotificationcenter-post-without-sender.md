# Notifications without a sender

`nsnotificationcenter-post-without-sender.m` registers observers for no sender, for one sender and for another one, with and
without a name, by selector and with a block, and posts to each without a sender, with its sender and with the other one. An
observer of one sender only gets the notifications of that sender. Before the change it also got those without a sender.

Prints `PASS`. Passes on macOS 26.7.3.
