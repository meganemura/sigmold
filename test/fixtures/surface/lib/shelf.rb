# frozen_string_literal: true

module Shelf
  def self.constants(item) = [item.name]
  def self.const_get(item) = item.name
  def self.count = 1
  def self.helper = 2
  private_class_method :helper

  def self.extra = 3

  module Label
    def self.name(item) = item.name
    def self.print = nil
  end

  Item = Data.define(:name)

  class Parent
    def label = 1
    def self.size = 1
    private def secret = 2
  end

  class Child < Parent
    def label = 3
    def self.size = 3
    def secret = 4
    def added = 5
  end
end
