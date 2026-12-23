# frozen_string_literal: true
require File.expand_path('../teststrap', __FILE__)
require 'rabl/tracker'

context "Rabl::Tracker" do
  helper(:track) do |source|
    template = Struct.new(:source).new(source)
    Rabl::Tracker.call("posts/show", template)
  end

  asserts "tracks extends and partial with single or double quotes, with or without parens, and deduplicates" do
    source = <<~RABL
      extends "categories/show"
      extends('shared/base.json')
      partial "users/card", :object => @user
      partial('users/card', :object => @other)
      partial("v1/items/_row", :object => @item)
    RABL
    track(source)
  end.equals(["categories/show", "shared/base.json", "users/card", "v1/items/_row"])

  asserts "returns an empty list when a template has no extends or partial calls" do
    track("object @post\nattributes :id, :title\n")
  end.equals([])

  asserts "tracks hyphenated and uppercase template names in extends and partial" do
    source = <<~RABL
      extends "posts/user-card"
      partial("v1/Admin/item", :object => @item)
      extends 'Admin/user-profile.json'
      partial 'shared/Nav-Bar', :object => @nav
    RABL
    track(source)
  end.equals(["posts/user-card", "Admin/user-profile.json", "v1/Admin/item", "shared/Nav-Bar"])
end
