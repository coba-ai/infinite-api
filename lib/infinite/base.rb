# frozen_string_literal: true

module Infinite
  # Base class for every Infinite resource — the AR-like contract.
  #
  # Subclasses declare endpoint + attributes + (optional) actions:
  #
  #   class Infinite::Customer < Infinite::Base
  #     collection_path "/v1/customers"
  #     attribute :id,        :string
  #     attribute :email,     :string
  #     attribute :firstName, :string
  #
  #     action :submit   # → customer.submit! hits POST /v1/customers/{id}/submit
  #   end
  #
  # Class methods: find, find_by, all, where, order, limit, first, count, create, create!
  # Instance methods: save, save!, update, update!, destroy, reload, persisted?, new_record?,
  #                   attributes, changes, changed?, errors, to_h
  #
  # Field naming: attribute names match the API payload verbatim (typically camelCase).
  # This preserves a 1:1 mapping with the official docs and reduces surprise when debugging.
  class Base
    include ActiveModel::Model
    include ActiveModel::Attributes
    include ActiveModel::Dirty
    include ActiveModel::Validations

    class << self
      # Overrides ActiveModel::Attributes.attribute to additionally generate
      # a snake_case alias for camelCase-named attributes. Makes
      # +customer.first_name+ work alongside +customer.firstName+ without
      # changing the wire format — both accessors share the same underlying
      # storage and participate in dirty tracking identically.
      #
      # No alias is generated if the attribute name is already snake_case,
      # or if the snake alias would collide with an existing method.
      def attribute(name, *args, **kwargs)
        super
        source = name.to_s
        snake  = source.underscore
        return if snake == source

        getter = "def #{snake}; public_send(:#{source}); end"
        setter = "def #{snake}=(value); public_send(:#{source}=, value); end"

        # Use class_eval so the snake_case methods are instance methods on
        # the subclass, and defer to the original so dirty tracking is
        # transparently shared.
        class_eval(getter, __FILE__, __LINE__ - 4) unless method_defined?(snake)
        class_eval(setter, __FILE__, __LINE__ - 4) unless method_defined?("#{snake}=")
      end

      def inherited(subclass)
        super
        subclass.instance_variable_set(:@collection_path, nil)
        subclass.instance_variable_set(:@primary_key,     :id)
        subclass.instance_variable_set(:@update_verb,     :patch)
        subclass.instance_variable_set(:@actions,         {})
        subclass.instance_variable_set(:@disabled_ops,    Set.new)
        subclass.instance_variable_set(:@singleton,       false)
      end

      # Declare or read the collection path. Defaults to "/v1/<dasherized_pluralized_class>".
      def collection_path(path = nil)
        @collection_path = path if path
        @collection_path ||= default_collection_path
      end

      def default_collection_path
        name_part = name.to_s.split("::").last
        return nil if name_part.nil? || name_part.empty?

        "/v1/#{name_part.pluralize.underscore.dasherize}"
      end

      # Name of the record's primary-key *field* (default :id).
      # Distinct from the URL path param, which may use a different name (e.g. customerId).
      def primary_key(name = nil)
        @primary_key = name if name
        @primary_key
      end

      def update_verb(verb = nil)
        @update_verb = verb if verb
        @update_verb
      end

      # Restricts which declared attributes flow into update request bodies.
      # Useful when the API's UpdateDto accepts a narrower set of fields than
      # the resource's response (e.g. UpdateEndpointDto has no +disabled+,
      # even though the endpoint response includes it).
      #
      #   class Webhook::Endpoint < Base
      #     update_verb :put
      #     updatable_attributes :url, :description, :filterTypes, :metadata
      #   end
      #
      # When +updatable_attributes+ is not set, all dirty declared attributes
      # are candidates (PATCH) or all declared attributes are sent (PUT).
      def updatable_attributes(*names)
        @updatable_attributes = names.map(&:to_s) unless names.empty?
        @updatable_attributes || []
      end

      # Build the URL for a single record.
      def member_path(id)
        raise ArgumentError, "id cannot be nil" if id.nil? || id.to_s.empty?

        "#{collection_path}/#{id}"
      end

      # Declares a custom action endpoint.
      #
      #   action :submit                  # POST /v1/customers/{id}/submit        → record.submit!(**params)
      #   action :cancel, verb: :post     # POST /v1/transfers/{id}/cancel        → record.cancel!
      #   action :archive, path: :archive # POST /v1/documents/{id}/archive       → record.archive!
      #   action :validate, on: :collection, verb: :post
      #     # POST /v1/external-bank-accounts/validate → Klass.validate!(**params)
      #
      # Action POSTs do NOT auto-attach an Idempotency-Key — actions are
      # state transitions, not creates, and an idempotency key is not
      # meaningful for them.
      def action(action_name, verb: :post, path: nil, on: :member)
        path ||= action_name.to_s.dasherize
        @actions[action_name] = { verb: verb, path: path, on: on }

        if on == :member
          define_method("#{action_name}!") do |**params|
            raise Error, "#{action_name}! requires a persisted record" unless persisted?

            url = "#{self.class.member_path(id)}/#{path}"
            response = dispatch_action(verb, url, params.empty? ? nil : params)
            reload_from_response!(response)
            self
          end
        else
          define_singleton_method("#{action_name}!") do |**params|
            url = "#{collection_path}/#{path}"
            args = params.empty? ? nil : params
            response = if verb == :post
                         Infinite.client.post(url, args, idempotent: false)
                       else
                         Infinite.client.public_send(verb, url, args)
                       end
            response.data
          end
        end
      end

      # Turn off one or more CRUD operations at the class level.
      #   disable :destroy
      #   disable :create, :update
      def disable(*ops)
        @disabled_ops.merge(ops.map(&:to_sym))
      end

      # Declares a lazy collection association.
      #
      #   class Customer < Base
      #     has_many :transfers, class_name: "Infinite::Transfer",
      #              path: "/v1/customers/{id}/transfers"
      #     has_many :accounts, class_name: "Infinite::Account",
      #              path: "/v1/accounts/customer/{id}"
      #   end
      #
      # Generates +customer.transfers+ returning an {Infinite::Query} scoped
      # to the association path. The Query still supports .where/.limit/etc.
      # +{id}+ in +path+ is substituted with the receiver's primary key.
      def has_many(name, class_name:, path:)
        define_method(name) do
          klass = Object.const_get(class_name)
          resolved_path = path.gsub("{id}", id.to_s)
          Query.new(klass, collection_path: resolved_path)
        end
      end

      # Declares a lazy singular association fetched by id on an attribute.
      #
      #   belongs_to :counterparty, class_name: "Infinite::Counterparty",
      #              foreign_key: :counterpartyId
      def belongs_to(name, class_name:, foreign_key:)
        define_method(name) do
          fk = public_send(foreign_key)
          return nil if fk.nil? || fk.to_s.empty?

          Object.const_get(class_name).find(fk)
        end
      end

      def operation_supported?(op)
        !@disabled_ops.include?(op.to_sym)
      end

      # Marks the resource as a singleton (e.g. organizations/current).
      # Disables find/all/create/destroy; +current+ becomes the accessor.
      def singleton!(path)
        @singleton = true
        @collection_path = path
        disable :create, :destroy
      end

      def singleton?
        @singleton
      end

      # ---- Query entry points ----
      def all
        if singleton?
          raise NotSupported,
                "#{self} is a singleton resource — use .current (no list/query entry points)"
        end
        Query.new(self)
      end

      def where(**conditions)   = all.where(**conditions)
      def order(*fields)        = all.order(*fields)
      def limit(n)              = all.limit(n)
      def offset(n)             = all.offset(n)
      def page_size(n)          = all.page_size(n)
      def starting_after(id)    = all.starting_after(id)
      def expand(*assocs)       = all.expand(*assocs)
      def first                 = all.first
      def count                 = all.count

      def find(id)
        if singleton?
          raise NotSupported,
                "#{self} is a singleton resource — use .current instead of .find"
        end
        ensure_supported!(:find)
        response = Infinite.client.get(member_path(id))
        new_from_api(response.data)
      end

      def find_by(**conditions)
        where(**conditions).first
      end

      # Create a new record. Returns the record (persisted or not).
      # On validation failure, returns an unpersisted record with populated +errors+.
      def create(**attributes)
        ensure_supported!(:create)
        record = new(**attributes)
        record.save
        record
      end

      def create!(**attributes)
        record = create(**attributes)
        return record if record.persisted?

        raise ValidationError.new(
          "Validation failed: #{record.errors.full_messages.join(", ")}",
          status: 422,
          error_type: "ValidationError",
          details: record.errors.to_hash.flat_map { |f, msgs| msgs.map { |m| { "field" => f.to_s, "message" => m } } }
        )
      end

      # Singleton accessor (for resources like Infinite::Organization.current).
      def current
        raise Error, "#{self} is not a singleton resource" unless singleton?

        response = Infinite.client.get(collection_path)
        new_from_api(response.data)
      end

      # Hydrate an instance from an API payload Hash without triggering setters that
      # would mark the record dirty. Used by find / create / each / update paths.
      def new_from_api(payload)
        return nil if payload.nil?

        record = allocate
        record.send(:__init_from_api__, payload)
        record
      end

      def ensure_supported!(op)
        return if operation_supported?(op)

        raise Error, "#{self} does not support #{op}"
      end
    end

    # ---- Instance API ----

    def initialize(attrs = {})
      @extra_attrs = {}
      super
      @persisted = false
    end

    # Permissive assignment: Infinite's create request bodies use flat fields
    # (e.g. firstName, dateOfBirth on POST /v1/customers/individuals) while
    # responses nest those under +customerDetails+. Rather than declaring
    # every possible request-only field as an attribute, we collect unknowns
    # in +@extra_attrs+ and merge them into the wire payload. Declared
    # attributes still participate in ActiveModel dirty tracking.
    def _assign_attribute(k, v)
      public_send("#{k}=", v)
    rescue NoMethodError
      (@extra_attrs ||= {})[k.to_s] = v
    end

    def persisted?
      @persisted ? true : false
    end

    def new_record?
      !persisted?
    end

    # Canonical record id. When primary_key is :id (the default), this method
    # shares a name with the ActiveModel-generated accessor and would recurse
    # through itself if defined naively. Delegate via +read_attribute+ from
    # ActiveModel::AttributeMethods, which is the supported public path for
    # reading attribute values by name.
    def id
      read_attribute_for_validation(self.class.primary_key.to_s)
    end

    def save
      if persisted?
        update_record
      else
        create_record
      end
      true
    rescue ValidationError => e
      attach_remote_validation_errors(e)
      false
    end

    def save!
      return self if save

      raise ValidationError.new(
        "Validation failed: #{errors.full_messages.join(", ")}",
        status: 422,
        error_type: "ValidationError",
        details: errors.to_hash.flat_map { |f, msgs| msgs.map { |m| { "field" => f.to_s, "message" => m } } }
      )
    end

    def update(**new_attributes)
      assign_attributes(new_attributes)
      save
    end

    def update!(**new_attributes)
      assign_attributes(new_attributes)
      save!
    end

    def destroy
      self.class.ensure_supported!(:destroy)
      raise Error, "Cannot destroy a new record" unless persisted?

      Infinite.client.delete(self.class.member_path(id))
      @persisted = false
      self
    end

    def reload
      raise Error, "Cannot reload a new record" unless persisted?

      response = Infinite.client.get(instance_path)
      __assign_from_api__(response.data)
      @persisted = true
      clear_changes_information if respond_to?(:clear_changes_information)
      self
    end

    # Member-level URL for this instance — accounts for singleton resources,
    # which use collection_path for both reads and writes (no id segment).
    def instance_path
      self.class.singleton? ? self.class.collection_path : self.class.member_path(id)
    end

    def to_h
      attributes
    end

    def inspect
      attrs = attributes.map { |k, v| "#{k}: #{v.inspect}" }.join(", ")
      "#<#{self.class} #{attrs}>"
    end

    # @api private
    def reload_from_response!(response)
      payload = response.data
      return unless payload.is_a?(Hash)

      __assign_from_api__(payload)
      @persisted = true
      clear_changes_information if respond_to?(:clear_changes_information)
    end

    private

    def __init_from_api__(payload)
      @attributes = self.class._default_attributes.deep_dup if self.class.respond_to?(:_default_attributes)
      __assign_from_api__(payload)
      @persisted = true
      clear_changes_information if respond_to?(:clear_changes_information)
      self
    end

    def __assign_from_api__(payload)
      return if payload.nil?

      payload.each do |key, value|
        setter = "#{key}="
        public_send(setter, value) if respond_to?(setter)
      end
    end

    def create_record
      self.class.ensure_supported!(:create)
      # Resource creates opt into the auto Idempotency-Key default.
      response = Infinite.client.post(self.class.collection_path, payload_for_create, idempotent: true)
      reload_from_response!(response)
    end

    # Helper for action DSL — POST actions explicitly opt out of idempotency,
    # PATCH/PUT/DELETE actions fall through to the default.
    def dispatch_action(verb, url, args)
      if verb == :post
        Infinite.client.post(url, args, idempotent: false)
      else
        Infinite.client.public_send(verb, url, args)
      end
    end

    def update_record
      self.class.ensure_supported!(:update)
      payload = payload_for_update
      return if payload.empty?

      response = Infinite.client.public_send(self.class.update_verb, instance_path, payload)
      reload_from_response!(response)
    end

    # Full attribute set, nil values dropped, primary_key stripped on create.
    def payload_for_create
      merged = attributes.compact.merge(@extra_attrs || {})
      merged.delete(self.class.primary_key.to_s)
      merged
    end

    # Builds the request body for +save+ on an already-persisted record.
    #
    # - PATCH (default): partial update. Sends only dirty-tracked declared
    #   attributes + any undeclared extras from permissive init.
    # - PUT: the API treats PUT as full replacement (verified with
    #   Webhook::Endpoint — PUT with a partial body returns 400). Sends the
    #   full declared attribute set.
    #
    # When the resource declares {updatable_attributes}, the payload is
    # filtered down to that allow-list regardless of verb.
    def payload_for_update
      source =
        if self.class.update_verb == :put
          attributes.compact
        else
          changed.to_h { |field| [field, public_send(field)] }
        end

      allowed = self.class.updatable_attributes
      source = source.slice(*allowed) if allowed.any?

      source.merge(@extra_attrs || {}).tap { |h| h.delete(self.class.primary_key.to_s) }
    end

    def attach_remote_validation_errors(error)
      Array(error.details).each do |d|
        field = d["field"] || d[:field]
        msg   = d["message"] || d[:message]
        next unless field && msg

        errors.add(field.to_s.to_sym, msg)
      end
      errors.add(:base, error.message) if errors.empty? && error.message
    end
  end
end
