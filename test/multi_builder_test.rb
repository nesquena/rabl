# frozen_string_literal: true

require 'json'
require File.expand_path('../teststrap', __FILE__)
require 'rabl/template'
require File.expand_path('../models/ormless', __FILE__)

context "Rabl::MultiBuilder" do
  helper(:multi_builder) { |objects, options| Rabl::MultiBuilder.new(objects, options) }
  helper(:builder)       {                    Rabl::Builder.new(nil, {}) }
  helper(:engine)        { |object|           Rabl::Engine.new("").apply(nil, :object => object) }

  context "#initialize" do
    setup do
      Rabl::MultiBuilder.new([], {})
    end

    asserts_topic.assigns :options
    asserts_topic.assigns :data
    asserts_topic.assigns :engine_to_builder
    asserts_topic.assigns :cache_key_to_engine
  end

  context "#to_a" do
    setup do
      Rabl::MultiBuilder.new([], {})
    end

    asserts "returns an array" do
      topic.to_a
    end.kind_of(Array)

    context "with exclude_empty_values_in_collections enabled" do
      setup do
        Rabl.configuration.exclude_nil_values = true
        Rabl.configuration.exclude_empty_values_in_collections = true
        users = [User.new(:name => nil), User.new(:name => 'alice'), User.new(:name => nil)]
        Rabl::MultiBuilder.new(users, { :attributes => [{ :name => :name }] })
      end

      asserts "drops empty hashes from the rendered collection" do
        topic.to_a
      end.equals([{ :name => 'alice' }])

      teardown do
        Rabl.configuration.exclude_nil_values = false
        Rabl.configuration.exclude_empty_values_in_collections = false
      end
    end
  end

  context "#map_cache_key_to_engine" do
    asserts "maps the cache keys to the engines" do
      mb = multi_builder [], {}
      e = engine User.new
      mock(e).cache_key.returns(['cache key'])
      mb.send(:map_cache_key_to_engine, e)
      mb.instance_variable_get('@cache_key_to_engine').values.include?(e)
    end.equals(true)
  end

  context "#read_cache_results" do
    setup do
      mb = multi_builder [], {}
      mb.instance_variable_set('@cache_key_to_engine', { 'cache_key' => engine(User.new) })
      mb
    end

    asserts "uses read_multi to find all of the cached values with keys" do
      mock(Rabl.configuration.cache_engine).read_multi('cache_key').returns({})
      topic.send(:read_cache_results)
    end
  end

  context "replace_engines_with_cache_results" do
    asserts "replaces the builders' engines with the cache results" do
      mb = multi_builder [], {}
      e = engine User.new
      b = builder
      mb.instance_variable_set('@cache_key_to_engine', { 'cache_key' => e })
      mb.instance_variable_set('@engine_to_builder', { e => b })
      b.instance_variable_set('@_engines', [e])
      mb.instance_variable_set('@cache_results', { 'cache_key' => '{}' })

      mock(b).replace_engine(e, '{}')
      mb.send(:replace_engines_with_cache_results)
    end

    asserts "does not raise an error when cache results contain unknown keys" do
      mb = multi_builder [], {}
      mb.instance_variable_set('@cache_key_to_engine', {})
      mb.instance_variable_set('@engine_to_builder', {})
      mb.instance_variable_set('@cache_results', { 'unknown_key' => '{}' })

      mb.send(:replace_engines_with_cache_results)
      true
    end.equals(true)

    asserts "does not raise an error when engine maps to nil builder" do
      mb = multi_builder [], {}
      e = engine User.new
      mb.instance_variable_set('@cache_key_to_engine', { 'cache_key' => e })
      mb.instance_variable_set('@engine_to_builder', {})
      mb.instance_variable_set('@cache_results', { 'cache_key' => '{}' })

      mb.send(:replace_engines_with_cache_results)
      true
    end.equals(true)
  end
end
