# frozen_string_literal: true

module Shelf
  def self.count = 1
  def self.helper = 2
  private_class_method :helper

  def self.extra = 3

  module Label
    def self.name(item) = item.name
  end

  Item = Data.define(:name)
end
