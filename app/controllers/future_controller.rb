# frozen_string_literal: true

# /future: "Brethreign Tomorrow", a public scroll-through tour of what we're
# building next, ending with an invitation to give. Open to guests and the
# apps; the numbers come from LandingNumbers so they match the home page.
class FutureController < ApplicationController
  def show
    @numbers = LandingNumbers.current
  end
end
