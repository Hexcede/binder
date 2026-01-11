--!strict
--!optimize 2

local Packages = script.Parent.Parent.Parent

local Observe = require(Packages.Observe)
local Future = require(Packages.Future)
local Owned = require(Packages.Owned)

local Types = require(script.Parent.Parent.Types)

type Signal<T...> = Types.Signal<T...>
type Future<T...> = Types.Future<T...>

type Cleanup = Types.Cleanup

type Lifetime = Types.Lifetime

type LifetimeMapper<K> = Types.LifetimeMapper<K>

type RefCounter<T> = Types.RefCounter<T>

type Mapper<K, V> = Types.Mapper<K, V>

type Constructor<T, B> = Types.Constructor<T, B>
type Binder<T, B> = Types.Binder<T, B>

local OwnedSignal = require(script.Parent.Parent.Owned.OwnedSignal)

local function GenericBinder<T, B>(constructor: Constructor<T, B>, lifetimeMapper: LifetimeMapper<T>?): Binder<T, B>
    local lifetimes: LifetimeMapper<T> = lifetimeMapper or Owned.LifetimeMapper(Owned.Lifetime())

    local addedSignals = Owned.Mapper(lifetimes, OwnedSignal)
    local removedSignals = Owned.Mapper(lifetimes, OwnedSignal)

    local bindingsMapper = Owned.Mapper(lifetimes, function(object: T, lifetime: Lifetime): Future<B>
        local function fireAdded(binding: B)
            if addedSignals.Has(object) then
                addedSignals.Add(object):Fire(binding)
            end
        end

        local function fireRemoved(binding: B)
            if removedSignals.Has(object) then
                removedSignals.Add(object):Fire(binding)
            end
        end

        local constructorThread: thread

        local future: Future<B> = Future.new(function()
            -- We should only construct the object after its been mapped or we'll stack overflow, so we need to wait for that
            -- TODO: Maybe implement this logic as e.g. AsyncMapper?
            constructorThread = coroutine.running()
            coroutine.yield()

            local binding, cleanup = constructor(object)

            if cleanup then
                lifetime.Add(cleanup)
            end

            return binding
        end)

        local function fireSignals(binding: B)
            if not lifetime.IsAlive() then
                return
            end

            fireAdded(binding)

            lifetime.Add(function()
                fireRemoved(binding)
            end)
        end

        return future, function()
            -- Actually begin constructing the object
            task.spawn(constructorThread)
            future:After(fireSignals)
        end
    end)

    local function Has(object: T)
        if not bindingsMapper.Has(object) then
            return false
        end

        return true
    end

    local Remove = bindingsMapper.Drop

    local GetAddedSignal = addedSignals.Use
    local GetRemovedSignal = removedSignals.Use

    local function Get(object: T): B?
        if not Has(object) then
            return nil
        end

        local future = bindingsMapper.Get(object)

        if not future then
            return nil
        end

        if future:IsPending() then
            return nil
        end

        return future:Unwrap()
    end

    local AddReference = bindingsMapper.AddReference
    local Add = bindingsMapper.Add

    local function AddAsync(object: T): B
        return Add(object):Await()
    end

    local function ObserveBinder(object: T, callback: (binder: B) -> Cleanup?): Cleanup
        local binderLifetime = lifetimes.Use(object)

        local addedSignal = addedSignals.Use(object, binderLifetime)
        local removedSignal = removedSignals.Use(object, binderLifetime)

        binderLifetime.Add(Observe.SetClearSignals(Get(object), addedSignal, removedSignal, function(binder: B?)
            if not binder then
                return
            end

            return callback(binder)
        end))

        return binderLifetime.Drop
    end

    local function Await(object: T): B
        local addedSignal = GetAddedSignal(object)

        while not Has(object) do
            addedSignal:Wait()
        end

        return Add(object):Await()
    end

    local function Use(lifetime: Lifetime, object: T): B
        local bindingRef = AddReference(object)

        return (bindingRef.Use(lifetime)):Await()
    end

    local function Bind(object: T): (Cleanup, B)
        local bindingRef = AddReference(object)
        local future, removeRef = bindingRef.Use()

        return removeRef, future:Await()
    end

    local self = {
        Has = Has,
        Get = Get,
        Await = Await,

        AddReference = AddReference,
        Add = Add,
        AddAsync = AddAsync,
        Use = Use,
        Bind = Bind,

        GetAddedSignal = GetAddedSignal,
        GetRemovedSignal = GetRemovedSignal,

        Observe = ObserveBinder,

        Remove = Remove,
    }

    return self
end

return GenericBinder