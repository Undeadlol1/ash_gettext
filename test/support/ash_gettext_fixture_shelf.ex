defmodule AshGettextFixture.ShelfGettext do
  @moduledoc "A second backend, for an enum whose catalogs are not its domain's."
  use Gettext.Backend, otp_app: :ash_gettext, priv: "priv/test_gettext"
end

defmodule AshGettextFixture.ShelfKind do
  @moduledoc false
  use AshGettext.Enum,
    backend: AshGettextFixture.ShelfGettext,
    text_domain: "fixture",
    values: [placed: [label: "Order placed"]]
end

defmodule AshGettextFixture.Shelf do
  @moduledoc "Has two relationships to itself: Ash loads one of them in a task."

  use Ash.Resource,
    domain: AshGettextFixture.Shelves,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshGettext.Resource]

  actions do
    defaults([:read, create: [:kind, :status, :parent_id]])
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:kind, AshGettextFixture.ShelfKind, public?: true)
    attribute(:status, AshGettextFixture.ParcelStatus, public?: true)
  end

  relationships do
    belongs_to(:parent, __MODULE__, public?: true)
    has_many(:upper, __MODULE__, destination_attribute: :parent_id)
    has_many(:lower, __MODULE__, destination_attribute: :parent_id)
  end
end

defmodule AshGettextFixture.Shelves do
  @moduledoc false
  use Ash.Domain, extensions: [AshGettext.Domain], validate_config_inclusion?: false

  gettext do
    backend(AshGettextFixture.Gettext)
    default_locale("en")
    text_domain("fixture")
    locale_resolver(AshGettextFixture.ActorLanguage)
  end

  resources do
    resource(AshGettextFixture.Shelf)
  end
end
