Gem::Specification.new do |spec|
  spec.name          = "shipped"
  spec.version       = "0.2.0"
  spec.authors       = ["Hive Demo"]
  spec.email         = ["demo@hive.dev"]

  spec.summary       = "Tiny CLI for tracking what you shipped today."
  spec.description   = <<~DESC
    Collects local git commits across configured repos plus manually-logged
    items, then prints a markdown report you can paste into Slack or a
    weekly review.
  DESC
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 3.0"

  spec.files         = Dir["lib/**/*", "bin/*", "README.md", "LICENSE"]
  spec.executables   = ["shipped"]
  spec.require_paths = ["lib"]

  spec.add_dependency "tomlrb", "~> 2.0"
  spec.add_dependency "racc", "~> 1.8"
end
