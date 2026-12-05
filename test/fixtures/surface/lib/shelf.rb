# frozen_string_literal: true

module Shelf
  def self.count = 1
  def self.helper = 2
  private_class_method :helper

  def self.extra = 3

  Item = Data.define(:name)
end
