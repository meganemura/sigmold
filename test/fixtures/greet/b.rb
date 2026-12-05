module Greet
  class Name
    attr_reader :text
    def initialize(text) = @text = text.upcase
  end

  def self.hello(name) = name.empty? ? "hello" : "hello, #{name}"
  def self.name_of(text) = Name.new(text)
end
