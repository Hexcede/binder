--!strict
--!optimize 2

local Packages = script.Parent.Parent

local Signal = require(Packages.Signal)
local Future = require(Packages.Future)
local Owned = require(Packages.Owned)

export type Signal<T...> = Signal.Signal<T...>
export type Future<T...> = Future.Future<T...>

export type WeakMode = Owned.WeakMode

export type Lifetime = Owned.Lifetime
export type LifetimeMapper<K> = Owned.LifetimeMapper<K>
export type Mapper<K, V> = Owned.Mapper<K, V>

export type RefCounter<T> = Owned.RefCounter<T>

export type Cleanup = () -> ()

export type Constructor<T, B> = (object: T) -> (B, Cleanup?)

export type Binder<T, B> = {
    --- @return Whether or not the object has a binder instantiated.
    Has: (object: T) -> boolean,

    --- @return The instantiated binding for the given instance if any
    Get: (object: T) -> B?,
    --- Creates or gets a counted reference to a binding for the given object. The binding will be created if it does not exist.
    --- @return A reference to the Future representing the created binding
    AddReference: (object: T) -> RefCounter<Future<B>>,
    --- Creates or gets a binding for the given object. The binding will be created if it does not exist.
    --- @return A Future for the binding
    Add: (object: T) -> Future<B>,
    --- Creates or gets a binding for the given object. The binding will be created if it does not exist.
    --- @return The created binding
    AddAsync: (object: T) -> B,
    --- Creates or gets the binding & refers to it on the given lifetime.
    Use: (lifetime: Lifetime, object: T) -> B,
    --- Constructs a binding if it doesn't exist & references it.
    --- @return A function which drops the reference
    --- @return The created binding
    Bind: (object: T) -> (Cleanup, B),

    --- @return A signal that fires when the binder is added.
    GetAddedSignal: (object: T) -> Signal<B>,
    --- @return A signal that fires when the binder is removed.
    GetRemovedSignal: (object: T) -> Signal<B>,

    --- Observes the instantiated binder for the given object, if any.
    --- @return A function that cleans up the observer.
    Observe: (object: T, callback: (binder: B) -> Cleanup?) -> Cleanup,

    --- Removes the binder from the object & cleans it up.
    Remove: (object: T) -> (),

    --- Waits for the binder to be created for the given object.
    Await: (object: T) -> B,
}

export type InstanceBinder<B> = Binder<Instance, B> & {
    --- Binds to the given `CollectionService` tag and automatically instantiates & cleans up binders using `.Use`.
    --- @return A function which unbinds the tag
    BindTo: (tag: string) -> Cleanup,
    --- Binds to the given `CollectionService` tag within the given container and automatically instantiates & cleans up binders using `.Use`.
    --- @return A function which unbinds the tag
    BindIn: (tag: string, container: Instance) -> Cleanup,

    --- Searches for the first ancestor that has the binder, excluding the given instance.
    --- @return The binding, if any
    FindFirstAncestor: (instance: Instance) -> B?,
    --- Observes an instantiated binder on the first ancestor for the given object, excluding itself.
    --- @return A function that cleans up the observer.
    ObserveFirstAncestor: (instance: Instance, callback: (binder: B) -> Cleanup?) -> Cleanup,
}

return nil