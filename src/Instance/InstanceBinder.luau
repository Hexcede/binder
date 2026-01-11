--!strict
--!optimize 2

local Packages = script.Parent.Parent.Parent

local Observe = require(Packages.Observe)
local Owned = require(Packages.Owned)

local Lifetime = Owned.Lifetime

local Types = require(script.Parent.Parent.Types)

type Cleanup = Types.Cleanup

type Lifetime = Types.Lifetime
type LifetimeMapper<K> = Types.LifetimeMapper<K>

type Constructor<T, B> = Types.Constructor<T, B>
type Binder<T, B> = Types.Binder<T, B>
type InstanceBinder<B> = Types.InstanceBinder<B>
type Signal<T...> = Types.Signal<T...>

local GenericBinder = require(script.Parent.Parent.Generic.GenericBinder)

local WEAK_KEYS = table.freeze({ __mode = "k" })

local function InstanceBinder<B>(constructor: Constructor<Instance, B>, lifetimeMapper: LifetimeMapper<Instance>?): InstanceBinder<B>
    local binder = GenericBinder(constructor, lifetimeMapper)

    -- A map of unique added/removed signals referencing a target instance
    local signalReferences = setmetatable({}, WEAK_KEYS)

    local function addSignalReference<T...>(instance: Instance, signal: Signal<T...>)
        signalReferences[signal] = instance

        return signal
    end

    local function GetAddedSignal(instance: Instance)
        return addSignalReference(instance, binder.GetAddedSignal(instance))
    end

    local function GetRemovedSignal(instance: Instance)
        return addSignalReference(instance, binder.GetRemovedSignal(instance))
    end

    local function BindTo(tag: string): Cleanup
        return Observe.Tagged(tag, binder.Bind)
    end

    local function BindIn(tag: string, container: Instance): Cleanup
        return Observe.Tagged(tag, function(instance: Instance)
            local lifetime: Lifetime = Lifetime()
            local bindingLifetime: Lifetime

            local function updateAncestry()
                if not instance:IsDescendantOf(container) then
                    return
                end

                if bindingLifetime then
                    bindingLifetime.Drop()
                    bindingLifetime = Lifetime(lifetime)
                end

                binder.Use(bindingLifetime, instance)
            end

            local ancestryChangedConnection = instance.AncestryChanged:Connect(updateAncestry)

            lifetime.Add(function()
                ancestryChangedConnection:Disconnect()
            end)

            updateAncestry()

            return lifetime.Drop
        end)
    end

    local function FindFirstAncestor(instance: Instance): B?
        local current = instance

        repeat
            local parent = current.Parent

            if not parent then
                break
            end

            current = parent

            -- If the current ancestor has the binder, return it
            if binder.Has(current) then
                return binder.Get(current)
            end
        until not current

        return nil
    end

    local function ObserveFirstAncestor(instance: Instance, callback: (binder: B) -> Cleanup?): Cleanup
        local lastInstance: Instance?
        local lastBinder: B?
        local cleanupBinderObserver: Cleanup?

        local isCleaned = false

        local cleanups: {Cleanup} = {}

        local function clearCleanups()
            local oldCleanups = table.clone(cleanups)

            table.clear(cleanups)

            for _, cleanup in oldCleanups do
                cleanup()
            end
        end

        local function updateTarget()
            if isCleaned then
                return
            end

            clearCleanups()

            local current = instance

            repeat
                local parent = current.Parent

                if not parent then
                    return
                end

                current = parent

                -- If the current ancestor has the binder, observe it and apply the callback
                if binder.Has(current) then
                    -- If the instance/binder reference has not actually changed, do nothing
                    if current == lastInstance and binder.Get(current) == lastBinder then
                        break
                    end

                    if cleanupBinderObserver then
                        cleanupBinderObserver()
                    end

                    lastInstance = current
                    lastBinder = nil

                    cleanupBinderObserver = binder.Observe(current, function(binder)
                        lastBinder = binder

                        local cleanup = callback(binder)

                        return function()
                            lastBinder = nil

                            if cleanup then
                                cleanup()
                            end

                            if isCleaned then
                                return
                            end

                            task.defer(updateTarget)
                        end
                    end)

                    break
                end

                local addedConnection = GetAddedSignal(current):Once(updateTarget)

                table.insert(cleanups, function()
                    addedConnection:Disconnect()
                end)
            until not current
        end

        local ancestryChanged = instance.AncestryChanged:Connect(updateTarget)

        updateTarget()

        local function cleanup()
            isCleaned = true

            if cleanupBinderObserver then
                cleanupBinderObserver()
            end

            clearCleanups()

            ancestryChanged:Disconnect()
        end

        return cleanup
    end

    local self: InstanceBinder<B> = {
        Has = binder.Has,
        Get = binder.Get,
        Await = binder.Await,

        AddReference = binder.AddReference,
        Add = binder.Add,
        AddAsync = binder.AddAsync,
        Use = binder.Use,
        Bind = binder.Bind,

        GetAddedSignal = GetAddedSignal,
        GetRemovedSignal = GetRemovedSignal,

        Observe = binder.Observe,

        FindFirstAncestor = FindFirstAncestor,
        ObserveFirstAncestor = ObserveFirstAncestor,

        Remove = binder.Remove,

        BindTo = BindTo,
        BindIn = BindIn,
    }

    return self
end

return InstanceBinder