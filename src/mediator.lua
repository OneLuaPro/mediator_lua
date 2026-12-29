-- Ids are never reused. The address of an object would not do, Lua gives the
-- memory of a collected subscriber to a new one.
local lastId = 0

local function getUniqueId()
  lastId = lastId + 1
  return lastId
end

-- Turns a priority into an index between 1 and last
local function toIndex(priority, last)
  local index = math.floor(priority)

  if not (index >= 1) then return 1 end
  if index > last then return last end
  return index
end

local function Subscriber(fn, options, channel)
  local sub = {
    options = options or {},
    fn = fn,
    channel = channel,
    removed = false,
    update = function(self, options)
      if options then
        self.fn = options.fn or self.fn
        self.options = options.options or self.options
      end
    end
  }
  sub.id = getUniqueId()
  return sub
end

-- Channel class and functions --

local function Channel(namespace, parent)
  return {
    stopped = false,
    namespace = namespace,
    callbacks = {},
    channels = {},
    parent = parent,
    published = nil, -- the list of callbacks that publish has used last

    -- Returns the list of callbacks for a change. A running publish keeps its
    -- own list, therefore the first change after a publish works on a copy.
    changeCallbacks = function(self)
      if self.published == self.callbacks then
        local copy = {}
        for i=1, #self.callbacks do copy[i] = self.callbacks[i] end
        self.callbacks = copy
        self.published = nil
      end

      return self.callbacks
    end,

    addSubscriber = function(self, fn, options)
      local callback = Subscriber(fn, options, self)
      local index = #self.callbacks + 1

      if options and options.priority then
        index = toIndex(options.priority, index)
      end

      table.insert(self:changeCallbacks(), index, callback)

      return callback
    end,

    getSubscriber = function(self, id)
      for i=1, #self.callbacks do
        local callback = self.callbacks[i]
        if callback.id == id then return { index = i, value = callback } end
      end
      local sub
      for _, channel in pairs(self.channels) do
        sub = channel:getSubscriber(id)
        if sub then break end
      end
      return sub
    end,

    setPriority = function(self, id, priority)
      local callback = self:getSubscriber(id)

      if callback then
        -- the subscriber may belong to a subchannel
        local channel = callback.value.channel
        local index = toIndex(priority, #channel.callbacks)
        local callbacks = channel:changeCallbacks()

        table.remove(callbacks, callback.index)
        table.insert(callbacks, index, callback.value)
      end
    end,

    addChannel = function(self, namespace)
      -- an existing channel stays, otherwise its subscribers would be lost
      self.channels[namespace] = self.channels[namespace] or
        Channel(namespace, self)
      return self.channels[namespace]
    end,

    hasChannel = function(self, namespace)
      return namespace and self.channels[namespace] and true
    end,

    getChannel = function(self, namespace)
      return self.channels[namespace] or self:addChannel(namespace)
    end,

    removeSubscriber = function(self, id)
      local callback = self:getSubscriber(id)

      if callback then
        -- the subscriber may belong to a subchannel
        local callbacks = callback.value.channel:changeCallbacks()

        callback.value.removed = true
        return table.remove(callbacks, callback.index)
      end
    end,

    publish = function(self, result, ...)
      -- callbacks may add, move and remove subscribers, see changeCallbacks
      local callbacks = self.callbacks
      self.published = callbacks

      for i = 1, #callbacks do
        local callback = callbacks[i]

        -- if it doesn't have a predicate, or it does and it's true then run it
        if not callback.removed and
          (not callback.options.predicate or callback.options.predicate(...))
        then
           -- just take the first result and insert it into the result table
          local value, continue = callback.fn(...)

          if value then table.insert(result, value) end
          if not continue then return result end
        end
      end

      if parent then
        return parent:publish(result, ...)
      else
        return result
      end
    end
  }
end

-- Mediator class and functions --

local Mediator = setmetatable(
{
  _VERSION = "1.1.2",
  Channel = Channel,
  Subscriber = Subscriber
},
{
  __call = function (fn, options)
    return {
      channel = Channel('root'),

      getChannel = function(self, channelNamespace)
        local channel = self.channel

        for i=1, #channelNamespace do
          channel = channel:getChannel(channelNamespace[i])
        end

        return channel
      end,

      subscribe = function(self, channelNamespace, fn, options)
        return self:getChannel(channelNamespace):addSubscriber(fn, options)
      end,

      getSubscriber = function(self, id, channelNamespace)
        return self:getChannel(channelNamespace):getSubscriber(id)
      end,

      removeSubscriber = function(self, id, channelNamespace)
        return self:getChannel(channelNamespace):removeSubscriber(id)
      end,

      publish = function(self, channelNamespace, ...)
        return self:getChannel(channelNamespace):publish({}, ...)
      end
    }
  end
})
return Mediator
