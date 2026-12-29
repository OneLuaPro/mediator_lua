describe("mediator", function()
  -- busted uses mediator itself, so the installed version is already loaded
  package.loaded['mediator'] = nil
  local Mediator = require 'mediator'
  local c, testfn, testfn2, testfn3

  before_each(function()
    m = Mediator()
    c = Mediator.Channel("test")
    testfn = function() end
    testfn2 = function() end
    testfn3 = function() end
  end)

  after_each(function()
    m = nil
    c = nil
    testfn = nil
    testfn2 = nil
    testfn3 = nil
  end)

  it("can register subscribers", function()
    local sub1 = c:addSubscriber(testfn)

    assert.are.equal(#c.callbacks, 1)
    assert.are.equal(c.callbacks[1].fn, testfn)
  end)

  it("can register lots of subscribers", function()
    local sub1 = c:addSubscriber(testfn)
    local sub2 = c:addSubscriber(testfn2)

    assert.are.equal(#c.callbacks, 2)
    assert.are.equal(c.callbacks[2].fn, sub2.fn)
  end)

  it("can register subscribers with specified priorities", function()
    local sub1 = c:addSubscriber(testfn)
    local sub2 = c:addSubscriber(testfn2)
    local sub3 = c:addSubscriber(testfn3, { priority = 1 })

    assert.are.equal(c.callbacks[1].fn, sub3.fn)
  end)

  it("can return subscribers", function()
    local sub1 = c:addSubscriber(testfn)
    local sub2 = c:addSubscriber(testfn2)

    gotten = c:getSubscriber(sub1.id)

    assert.are.equal(gotten.value, sub1)
  end)

  it("can change subscriber priority forward after being added", function()
    local sub1 = c:addSubscriber(testfn)
    local sub2 = c:addSubscriber(testfn2)

    c:setPriority(sub2.id, 1)

    assert.are.equal(c.callbacks[1], sub2)
  end)

  it("can change subscriber priority backwards after being added", function()
    local sub1 = c:addSubscriber(testfn)
    local sub2 = c:addSubscriber(testfn2)

    c:setPriority(sub1.id, 2)

    assert.are.equal(c.callbacks[2], sub1)
  end)

  it("can add subchannels", function()
    c:addChannel("level2")
    assert.are_not.equal(c.channels["level2"], nil)
  end)

  it("keeps an existing subchannel and its subscribers", function()
    local channel = c:addChannel("level2")
    local sub1 = channel:addSubscriber(testfn)

    assert.are.equal(channel, c:addChannel("level2"))
    assert.are.equal(sub1, c:getSubscriber(sub1.id).value)
  end)

  it("can check if a subchannel has been added", function()
    c:addChannel("level2")
    assert.is.truthy(c:hasChannel("level2"), true)
  end)

  it("can return channels", function()
    c:addChannel("level2")
    assert.is_not.equal(c:getChannel("level2"), nil)
  end)

  it("can remove subscribers by id", function()
    local sub1 = c:addSubscriber(testfn)
    local sub2 = c:addSubscriber(testfn2)

    c:removeSubscriber(sub2.id)

    assert.is.equal(c:getSubscriber(sub2.id), nil)
  end)

  it("can return a subscriber registered to a subchannel", function()
    c:addChannel("level2")

    local sub1 = c.channels["level2"]:addSubscriber(testfn)

    gotten = c:getSubscriber(sub1.id)

    assert.are.equal(gotten.value, sub1)
  end)

  it("can remove a subscriber registered to a subchannel", function()
    c:addChannel("level2")

    local sub1 = c.channels["level2"]:addSubscriber(testfn)

    c:removeSubscriber(sub1.id)

    assert.is.equal(c.channels["level2"]:getSubscriber(sub1.id), nil)
  end)

  it("can publish to a channel", function()
    local olddata = { test = false }
    local data = { test = true }

    local assertFn = function(data)
      olddata = data
    end

    local sub1 = c:addSubscriber(assertFn)
    c:publish({}, data)

    assert.is.truthy(olddata.test)
  end)

  it("ignores if you publish to a nonexistant subchannel", function()
    assert.is_not.error(function() m:publish({ "nope" }, data) end)
  end)

  it("ignores if you publish to a nonexistant subchannel with subchannels", function()
    assert.is_not.error(function() m:publish({ "nope", "wat" }, data) end)
  end)

  it("sends all the publish arguments to subscribers", function()
    local data = { test = true }
    local arguments

    local assertFn = function(data, wat, seven)
      arguments = { data, wat, seven }
    end

    local sub1 = c:addSubscriber(assertFn)
    c:publish({}, "test", data, "wat", "seven")

    assert.are.equal(#arguments, 3)
  end)

  it("can stop propagation", function()
    local olddata = { test = 0 }
    local data = { test = 1 }
    local data2 = { test = 2 }

    local assertFn = function(data)
      olddata = data
    end

    local assertFn2 = function(data)
      olddata = data2
    end

    local sub1 = c:addSubscriber(assertFn)
    local sub2 = c:addSubscriber(assertFn2)

    c:publish({}, data)

    assert.are.equal(olddata.test, 1)
  end)

  it("publishes to parent channels", function()
    local olddata = { test = false }
    local data = { test = true }

    local assertFn = function(...)
      olddata = data
    end

    c:addChannel("level2")

    local sub1 = c.channels["level2"]:addSubscriber(assertFn)

    c.channels["level2"]:publish({}, data)

    assert.is.truthy(olddata.test)
  end)

  it("can return a channel from the mediator level", function()
    assert.is_not.equal(m:getChannel({"test", "level2"}), nil)
    assert.are.equal(m:getChannel({"test", "level2"}), m:getChannel({"test"}):getChannel("level2"))
  end)

  it("can publish to channels from the mediator level", function()
    local assertFn = function(data, channel)
      olddata = data
    end

    local s = m:subscribe({"test"}, assertFn)

    assert.is_not.equal(m:getChannel({ "test" }):getSubscriber(s.id), nil)
  end)

  it("publishes to the proper subchannel", function()
    local a = spy.new(function() end)
    local b = spy.new(function() end)

    m:subscribe({ "request", "a" }, a)
    m:subscribe({ "request", "b" }, b)

    m:publish({ "request", "a" })
    m:publish({ "request", "b" })

    assert.spy(a).was.called(1)
    assert.spy(b).was.called(1)
  end)

  it("can return a subscriber at the mediator level", function()
    local assertFn = function(data, channel)
      olddata = data
    end

    local s = m:subscribe({"test"}, assertFn)

    assert.is_not.equal(m:getSubscriber(s.id, { "test" }), nil)
  end)


  it("can remove a subscriber at the mediator level", function()
    local assertFn = function(data)
      olddata = data
    end

    local s = m:subscribe({"test"}, assertFn)

    assert.is_not.equal(m:getSubscriber(s.id, { "test" }), nil)

    m:removeSubscriber(s.id, {"test"})

    assert.are.equal(m:getSubscriber(s.id, { "test" }), nil)
  end)

  it("can publish to a subscriber at the mediator level", function()
    local olddata = "wat"

    local assertFn = function(data)
      olddata = data
    end

    local s = m:subscribe({"test"}, assertFn)
    m:publish({ "test" }, "hi")

    assert.are.equal(olddata, "hi")
  end)

  it("can publish a subscriber to all parents at the mediator level", function()
    local olddata = "wat"
    local olddata2 = "watwat"

    local assertFn = function(data)
      olddata = data
      return nil, true
    end

    local assertFn2 = function(data)
      olddata2 = data
      return nil, true
    end

    c:addChannel("level2")

    local s = m:subscribe({ "test", "level2" }, assertFn)
    local s2 = m:subscribe({ "test" }, assertFn2)

    m:publish({ "test", "level2" }, "didn't read lol")

    assert.are.equal(olddata, "didn't read lol")
    assert.are.equal(olddata2, "didn't read lol")
  end)

  it("has predicates", function()
    local olddata = "wat"
    local olddata2 = "watwat"

    local assertFn = function(data)
      olddata = data
    end

    local assertFn2 = function(data)
      olddata2 = data
    end

    local predicate = function()
      return false
    end

    c:addChannel("level2")

    local s = m:subscribe({"test","level2"}, assertFn)
    local s2 = m:subscribe({"test"}, assertFn2, { predicate = predicate })

    m:publish({"test", "level2"}, "didn't read lol")

    assert.are.equal(olddata, "didn't read lol")
    assert.are_not.equal(olddata2, "didn't read lol")
  end)

  describe("with several subscribers", function()
    local log

    -- returns a callback that writes its name into the log
    local function logger(name)
      return function()
        log = log .. name
        return nil, true
      end
    end

    local function published(...)
      log = ""
      m:publish({ ... })
      return log
    end

    it("accepts every number as priority", function()
      m:subscribe({ "test" }, logger("a"))
      m:subscribe({ "test" }, logger("b"), { priority = 0 })
      m:subscribe({ "test" }, logger("c"), { priority = -1 })
      m:subscribe({ "test" }, logger("d"), { priority = 2.5 })
      m:subscribe({ "test" }, logger("e"), { priority = 99 })

      assert.are.equal("cdbae", published("test"))
    end)

    it("does not change the options of the caller", function()
      local options = { priority = 1 }

      m:subscribe({ "test" }, logger("a"), options)
      m:subscribe({ "test" }, logger("b"), options)

      assert.are.same({ priority = 1 }, options)
      assert.are.equal("ba", published("test"))
    end)

    it("keeps a changed priority within bounds", function()
      m:subscribe({ "test" }, logger("a"))
      local sub = m:subscribe({ "test" }, logger("b"))
      local channel = m:getChannel({ "test" })

      channel:setPriority(sub.id, 0)
      assert.are.equal("ba", published("test"))

      channel:setPriority(sub.id, 99)
      assert.are.equal("ab", published("test"))
    end)

    it("ignores the priority of an unknown subscriber", function()
      m:subscribe({ "test" }, logger("a"))

      assert.has_no.errors(function()
        m:getChannel({ "test" }):setPriority(-1, 1)
      end)
      assert.are.equal("a", published("test"))
    end)

    it("changes the priority in the subchannel of the subscriber", function()
      m:subscribe({ "test" }, logger("a"))
      m:subscribe({ "test", "level2" }, logger("b"))
      local sub = m:subscribe({ "test", "level2" }, logger("c"))

      m:getChannel({ "test" }):setPriority(sub.id, 1)

      assert.are.equal("a", published("test"))
      assert.are.equal("cba", published("test", "level2"))
    end)

    it("removes only the subscriber of the subchannel", function()
      m:subscribe({ "test" }, logger("a"))
      local sub = m:subscribe({ "test", "level2" }, logger("b"))

      assert.are.equal(sub, m:removeSubscriber(sub.id, { "test" }))
      assert.are.equal("a", published("test", "level2"))
    end)

    it("does not use an id again", function()
      local ids = {}

      for _ = 1, 5000 do
        local id = m:subscribe({ "test" }, testfn).id
        assert(not ids[id], "id used twice")
        ids[id] = true
        m:removeSubscriber(id, { "test" })
      end
    end)

    it("knows the channel of a subscriber", function()
      local sub = m:subscribe({ "test", "level2" }, testfn)

      assert.are.equal(m:getChannel({ "test", "level2" }), sub.channel)
    end)

    it("can remove subscribers while publishing", function()
      local first, third

      first = m:subscribe({ "test" }, function()
        log = log .. "a"
        m:removeSubscriber(first.id, { "test" })
        m:removeSubscriber(third.id, { "test" })
        return nil, true
      end)
      m:subscribe({ "test" }, logger("b"))
      third = m:subscribe({ "test" }, logger("c"))
      m:subscribe({ "test" }, logger("d"))

      assert.are.equal("abd", published("test"))
      assert.are.equal("bd", published("test"))
    end)

    it("calls new subscribers from the next publish on", function()
      local added = false

      m:subscribe({ "test" }, function()
        log = log .. "a"
        if not added then
          added = true
          m:subscribe({ "test" }, logger("b"), { priority = 1 })
          m:subscribe({ "test" }, logger("c"))
        end
        return nil, true
      end)

      assert.are.equal("a", published("test"))
      assert.are.equal("bac", published("test"))
    end)

    it("can publish to the same channel in a callback", function()
      local sub, depth = nil, 0

      sub = m:subscribe({ "test" }, function()
        log = log .. "a"
        depth = depth + 1
        if depth < 3 then
          m:publish({ "test" })
        else
          m:removeSubscriber(sub.id, { "test" })
        end
        return nil, true
      end)
      m:subscribe({ "test" }, logger("b"))

      assert.are.equal("aaabbb", published("test"))
      assert.are.equal("b", published("test"))
    end)
  end)
end)
