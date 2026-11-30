# frozen_string_literal: true

module FactoryBot
  module Preload
    module Helpers
      include ::FactoryBot::Syntax::Methods

      def self.load_models
        return unless defined?(Rails)

        models_path = Rails.application.root.join("app/models/**/*.rb")

        Dir[models_path].sort.each do |file|
          require_dependency file
        end
      end

      # Defines a helper method for every model that doesn't have one yet.
      #
      # This runs every time the module is included, which test frameworks do
      # once per test class or example group. Models that have been handled
      # already are skipped, so including the module again costs a lookup per
      # model instead of a `define_method` per model.
      def self.define_helper_methods
        forget_handled_models if helper_settings_changed?

        ActiveRecord::Base.descendants.each do |model|
          next if handled_models.key?(model)

          define_helper_method(model)
          handled_models[model] = true
        end
      end

      def self.define_helper_method(model)
        return if FactoryBot::Preload.reserved_tables.include?(model.table_name)

        helper_name = model.name.underscore.tr("/", "_").pluralize

        helper_name = FactoryBot::Preload.helper_name.call(
          model.name,
          helper_name
        )

        define_method(helper_name) do |name|
          factory(name, model)
        end
      end
      private_class_method :define_helper_method

      def self.handled_models
        @handled_models ||= {}.compare_by_identity
      end
      private_class_method :handled_models

      # The helpers depend on `helper_name` and `reserved_tables`, so they are
      # all defined again when either setting changes.
      def self.helper_settings_changed?
        settings = [
          FactoryBot::Preload.helper_name,
          FactoryBot::Preload.reserved_tables.dup
        ]

        return false if settings == @helper_settings

        @helper_settings = settings
        true
      end
      private_class_method :helper_settings_changed?

      def self.forget_handled_models
        handled_models.clear
      end
      private_class_method :forget_handled_models

      def self.included(_base)
        FactoryBot::Preload::Helpers.define_helper_methods
      end

      def factory(name, model = nil, &block)
        if block
          factory_set(name, &block)
        else
          factory_get(name, model)
        end
      end

      private def factory_get(name, model)
        factory = Preload.factories[model.name][name]

        if factory.blank? && Preload.factories[model.name].key?(name)
          factory = model.find(Preload.record_ids[model.name][name])
          Preload.factories[model.name][name] = factory
        end

        unless factory
          raise "Couldn't find #{name.inspect} factory " \
                "for #{model.name.inspect} model"
        end

        factory
      end

      private def factory_set(name, &block)
        record = instance_eval(&block)
        Preload.factories[record.class.name] ||= {}
        Preload.factories[record.class.name][name.to_sym] = record

        Preload.record_ids[record.class.name] ||= {}
        Preload.record_ids[record.class.name][name.to_sym] = record.id
      end
    end
  end
end
