# Stands in for OpenAI::Client in tests: no network, returns a canned answer
# and remembers the request it received.
class FakeOpenAIClient
  Message = Struct.new(:content, :refusal)
  Choice = Struct.new(:message, :finish_reason)
  Response = Struct.new(:choices)

  attr_reader :last_request

  # answer: any JSON answer (e.g. a trip plan); suggestions: the usual SuggestionsGenerator answer
  def initialize(suggestions: [], answer: nil, refusal: nil, finish_reason: :stop)
    @answer = (answer || { suggestions: suggestions }).to_json
    @refusal = refusal
    @finish_reason = finish_reason
  end

  def chat = self
  def completions = self

  def create(**params)
    @last_request = params
    content = @refusal ? nil : @answer
    Response.new([Choice.new(Message.new(content, @refusal), @finish_reason)])
  end
end
