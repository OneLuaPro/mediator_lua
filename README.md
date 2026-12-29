# mediator

Lets the parts of a program talk to each other without knowing each other. One part publishes an event on a channel, and all functions that have subscribed to this channel are called. This is the version of [Olivine-Labs/mediator_lua](https://github.com/Olivine-Labs/mediator_lua) for [OneLuaPro](https://github.com/OneLuaPro). It is written in Lua only and also runs on other systems. The test framework [busted](https://github.com/OneLuaPro/busted) uses it for its own events.

```lua
local mediator = require "mediator"()        -- creates a new mediator

mediator:subscribe({ "measurement" }, function(name, value)
   print("measured", name, value)
end)

mediator:publish({ "measurement" }, "voltage", 3.3)  --> measured  voltage  3.3
```

Several functions can subscribe to the same channel. A function that returns `nil, true` passes the event on, every other function stops it:

```lua
local mediator = require "mediator"()

mediator:subscribe({ "message" }, function(text)
   print("first", text)
   return nil, true                          -- passes the event on
end)
mediator:subscribe({ "message" }, function(text)
   print("second", text)                     -- stops the event
end)
mediator:subscribe({ "message" }, function(text)
   print("third", text)                      -- is never called
end)

mediator:publish({ "message" }, "hello")
--> first   hello
--> second  hello
```

## Channels

A channel is a table with one or more names. Each name leads one level deeper, like the folders of a path. An event is first published on its own channel and then on the channels above it, as long as every subscriber passes it on:

```lua
local mediator = require "mediator"()

mediator:subscribe({ "device", "error" }, function(text)
   print("error handler", text)
   return nil, true
end)
mediator:subscribe({ "device" }, function(text)
   print("device log", text)
   return nil, true
end)
mediator:subscribe({}, function(text)        -- the root, above all channels
   print("everything", text)
end)

mediator:publish({ "device", "error" }, "overheated")
--> error handler  overheated
--> device log     overheated
--> everything     overheated

mediator:publish({ "device" }, "switched on")
--> device log     switched on
--> everything     switched on
```

- Channels need not be created, the first use of a name does it. A misspelled name is therefore not an error, the event just finds no subscriber.
- Names can be all values except `nil` and NaN, for example numbers. `1` and `"1"` are different names.
- A subscriber does not learn the channel of the event. If it needs the name, pass it to `publish()` as an argument.

## Functions of the mediator

`require "mediator"` returns the module. Calling it creates a new mediator. Mediators are independent of each other.

### subscribe(channel, fn [, options])

Calls the function `fn` for every event on the channel and on the channels below it.

| Parameter | Meaning                                                      |
| --------- | ------------------------------------------------------------ |
| `channel` | Table with the names of the channel                          |
| `fn`      | Function that gets all arguments of `publish()` after the channel |
| `options` | Table with the options below. It can be left out.            |

| Option      | Meaning                                                      |
| ----------- | ------------------------------------------------------------ |
| `priority`  | Position among the subscribers of the channel, 1 is the first. Without it the new subscriber comes last. See [Order](#order). |
| `predicate` | Function that gets the same arguments as `fn`. `fn` is only called if it returns a true value. |

It returns the [subscriber](#subscribers), which is needed to unsubscribe.

`fn` can return two values:

| Result     | Meaning                                                      |
| ---------- | ------------------------------------------------------------ |
| `value`    | Is added to the results of `publish()`. `nil` and `false` are left out. |
| `continue` | With a true value the event goes on to the next subscriber. Otherwise it ends here. |

A predicate chooses the events. An event that is not chosen goes on to the next subscriber:

```lua
local mediator = require "mediator"()

mediator:subscribe({ "temperature" }, function(celsius)
   print("too hot", celsius)
end, { predicate = function(celsius) return celsius > 80 end })

mediator:publish({ "temperature" }, 25)
mediator:publish({ "temperature" }, 95)      --> too hot  95
```

### publish(channel, ...)

Calls the subscribers of the channel and of the channels above it with all further arguments. It returns a table with the results of the subscribers, in the order of the calls:

```lua
local mediator = require "mediator"()

mediator:subscribe({ "sum" }, function(a, b) return a + b, true end)
mediator:subscribe({ "sum" }, function(a, b) return a * b, true end)

local results = mediator:publish({ "sum" }, 3, 4)
print(#results, results[1], results[2])      --> 2  7  12
```

`publish()` returns when all subscribers have finished. An error in a subscriber ends `publish()` with this error, and the following subscribers are not called.

### removeSubscriber(id, channel)

Ends a subscription. `id` is the field `id` of the subscriber, `channel` its channel or one above it. It returns the subscriber, or nothing if the channel does not have it.

```lua
local mediator = require "mediator"()

local sub = mediator:subscribe({ "device", "error" }, print)
mediator:removeSubscriber(sub.id, { "device", "error" })
mediator:publish({ "device", "error" }, "nobody prints this")
```

### getSubscriber(id, channel)

Looks for a subscriber in the channel and in the channels below it. It returns a table with the fields `value`, the subscriber, and `index`, its position in its channel. If there is no such subscriber, it returns `nil`.

### getChannel(channel)

Returns the [channel object](#channel-objects).

## Subscribers

`subscribe()` returns a table with these fields:

| Field     | Meaning                                                      |
| --------- | ------------------------------------------------------------ |
| `id`      | Number of the subscriber. No other subscriber gets the same one. |
| `fn`      | The function                                                 |
| `options` | The options                                                  |
| `channel` | The [channel object](#channel-objects) it belongs to         |
| `removed` | `true` after the subscriber was removed, otherwise `false`   |

### subscriber:update(changes)

Replaces the function, the options or both. `changes` is a table with the fields `fn` and `options`. New options replace all old ones. A new `priority` has no effect here, use [setPriority](#setpriorityid-priority).

```lua
local mediator = require "mediator"()

local sub = mediator:subscribe({ "message" }, print)
sub:update { fn = function(text) print(text:upper()) end }
mediator:publish({ "message" }, "hello")     --> HELLO
```

## Channel objects

`getChannel()` returns an object for one channel. Its functions do the same as the ones of the mediator, but need no names of channels:

| Function                       | Meaning                                                      |
| ------------------------------ | ------------------------------------------------------------ |
| `addSubscriber(fn [, options])` | Like [subscribe](#subscribechannel-fn--options)              |
| `removeSubscriber(id)`         | Like [removeSubscriber](#removesubscriberid-channel)         |
| `getSubscriber(id)`            | Like [getSubscriber](#getsubscriberid-channel)               |
| `publish(results, ...)`        | Like [publish](#publishchannel-), but the first argument is the table for the results, usually `{}` |
| `getChannel(name)`             | Returns the channel with this name one level below and creates it if necessary |
| `hasChannel(name)`             | Returns `true` if this channel exists, otherwise `nil`. Nothing is created. |
| `addChannel(name)`             | The same as `getChannel(name)`                               |

### setPriority(id, priority)

Moves a subscriber to another position, 1 is the first. The subscriber can also belong to a channel below, then it moves within that channel. An unknown `id` is ignored.

```lua
local mediator = require "mediator"()

mediator:subscribe({ "message" }, function() print("a") return nil, true end)
local sub = mediator:subscribe({ "message" }, function() print("b") return nil, true end)

mediator:getChannel({ "message" }):setPriority(sub.id, 1)
mediator:publish({ "message" })
--> b
--> a
```

## Order

The subscribers of a channel are called one after the other. `priority` is the position at the moment of subscribing, not a rank that is kept. If two subscribers come with `priority = 1`, the later one is the first.

Numbers below 1 mean the first position, too large numbers the last one. Fractions are rounded down.

Subscribers may change subscriptions while an event is published:

- A removed subscriber is not called any more.
- New subscribers and new positions count from the next event on.

## Points to note

- A subscriber without `return nil, true` hides the event from all subscribers after it and from the channels above. If a subscriber is never called, look at the ones before it.
- The channel is always a table. `{ "device", "error" }` are two levels, `{ "device:error" }` is a single name.
- Every new name uses a little memory until the mediator is no longer used. Do not build names from data that is always different, for example from file names or times.
- A mediator works in one Lua state. To send data to another thread, use the lindas of [Lanes](https://lualanes.github.io/lanes/).

## Differences to the original module

OneLuaPro corrects some errors of version 1.1.2. Scripts that also run with the module from another source should not rely on this:

- `removeSubscriber()` and `setPriority()` also work from a channel above. The original module removes or displaces another subscriber there.
- An `id` is never used again. In the original module an old one can belong to a new subscriber later.
- Priorities out of range, also 0, are allowed. The original module raises an error, and `setPriority()` loses the subscriber.
- Subscribers can be removed while an event is published. The original module can raise an error.
- `addChannel()` keeps a channel that already exists. The original module replaces it, and its subscribers are lost.
- `setPriority()` ignores an unknown `id`, and subscribers have the fields `channel` and `removed`.

Older instructions name the functions `remove()` and `stopPropagation()` and a `context`. They do not exist in version 1.1.2.

The original module is no longer maintained. Its successor [mediator2](https://github.com/Tieske/mediator2) has different functions and is not part of OneLuaPro.

## Tests

The tests need [busted](https://github.com/lunarmodules/busted). Run them in the source directory:

```
busted spec
```

## License

mediator was written by Olivine Labs and is covered by the [MIT license](https://github.com/OneLuaPro/mediator_lua/blob/master/LICENSE).
