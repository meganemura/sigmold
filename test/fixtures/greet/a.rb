module Greet
  class Name
    attr_reader :text
    def initialize(text) = @text = text
  end

  def self.hello(name) = "hello, #{name}"
  def self.name_of(text) = Name.new(text)
end
