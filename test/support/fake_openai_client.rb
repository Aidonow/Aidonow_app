# Stands in for OpenAI::Client in tests: no network, returns a canned answer
# and remembers the request it received.
class FakeOpenAIClient
  Message = Struct.new(:content, :refusal)
  Choice = Struct.new(:message, :finish_reason)
  Response = Struct.new(:choices)

  attr_reader :last_request, :calls

  # answer: any JSON answer (e.g. a trip plan); suggestions: the usual SuggestionsGenerator answer;
  # answers: one answer per call, the last one repeated
  def initialize(suggestions: [], answer: nil, answers: nil, refusal: nil, finish_reason: :stop)
    @answers = (answers || [answer || { suggestions: suggestions }]).map(&:to_json)
    @refusal = refusal
    @finish_reason = finish_reason
    @calls = 0
  end

  def chat = self
  def completions = self

  def create(**params)
    @last_request = params
    content = @refusal ? nil : @answers[[@calls, @answers.size - 1].min]
    @calls += 1
    Response.new([Choice.new(Message.new(content, @refusal), @finish_reason)])
  end
end
