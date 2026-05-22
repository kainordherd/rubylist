module Email
  class InboundEmailRouter
    def initialize(parsed_message)
      @parsed_message = parsed_message
    end

    def call
      RecipientResolver.new(parsed_message.to_addresses + parsed_message.cc_addresses).call
    end

    private

    attr_reader :parsed_message
  end
end
