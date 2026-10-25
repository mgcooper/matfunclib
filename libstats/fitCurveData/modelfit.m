function Fit = modelfit(x, y, varargin)
   %MODELFIT Fit one of eleven models in its documented coordinates.
   %
   % Fit = modelfit(x, y)
   % Fit = modelfit(x, y, 'modeltype', modeltype)
   %
   % x and y are finite real vectors, except plane, general2nd and right
   % require an N-by-2 x and an N-element y. Outputs use column vectors.
   %
   % Name-value parameters (names and text values are case-insensitive):
   %   modeltype  linear (default), quadratic, originline, trig, trigoffset,
   %              plane, general2nd, right, exponential, power, satgrowth
   %   fitmethod  'ols' only: least squares in the fitting coordinates
   %   pickmethod 'auto' only
   %   weights    omitted, scalar 1, or an all-ones vector matching y
   %   useax      'none' only; the library does not create figures
   %   refpoints  scalar NaN only
   %
   % The eight direct models minimize sum((y - F(b, x)).^2) with A\y.
   % Exponential minimizes residuals in log(y), power in log10(y) versus
   % log10(x), and satgrowth in 1/y versus 1/x. All effective weights are 1.
   % Exponential requires y > 0; power requires x,y > 0; saturation requires
   % nonzero x,y. Saturation rejects a zero reciprocal intercept or prediction
   % denominator. Finite nonzero values remain valid, however small.
   %
   % Fit contains modeltype, fitmethod, coefs, yhat, residuals, weights and
   % predict. Fit.predict(newx) validates the selected model's predictors.
   % Fit.stats.SSE, SST and R2 describe the original response. R2 is NaN
   % when SST is zero. Fit.objective.scale and SSE describe the minimized
   % objective; its scale is identity, log, log10 or reciprocal.
   %
   % Named failures include InvalidData, InvalidShape, InvalidOption,
   % UnsupportedModel, UnsupportedOption, InvalidWeights, UnsupportedWeights,
   % RankDeficient, TransformDomain, SingularSaturation and NonfiniteResult,
   % each under the modelfit prefix. Unknown parameter names also fail.
   %
   % The F-over-A alignment in setupModel shows that building A strips the
   % coefficients off F. Keep each term above its column, including the long
   % general2nd and right regions.
   %
   % Source: PrattWiki, "MATLAB:Fitting", Duke University Pratt School of
   % Engineering. The page names no author. Its 27 September 2017 revision
   % serves EGR 103, BME 153 and EGR 224:
   % https://pundit.pratt.duke.edu/piki/index.php?title=MATLAB:Fitting&oldid=23115
   % The deferred fSSR fragment below retains that page's credit to Steven C.
   % Chapra, Applied Numerical Methods with MATLAB for Engineers and
   % Scientists, second edition, Section 14.5.
   %
   % See also: demo_modelfit, yorkfit, polyfit

   % Keep the scaffold's parser API while rejecting unimplemented controls.
   models = {'linear', 'quadratic', 'originline', 'trig', 'trigoffset', ...
      'plane', 'general2nd', 'right', 'exponential', 'power', 'satgrowth'};
   parser = inputParser;
   parser.FunctionName = mfilename;
   parser.CaseSensitive = false;
   parser.PartialMatching = false;
   parser.KeepUnmatched = false;
   addRequired(parser, 'x', @validateFiniteData);
   addRequired(parser, 'y', @validateFiniteData);
   addParameter(parser, 'modeltype', 'linear', ...
      @(value) validateChoice(value, models, 'UnsupportedModel'));
   addParameter(parser, 'fitmethod', 'ols', ...
      @(value) validateChoice(value, {'ols'}, 'UnsupportedOption'));
   addParameter(parser, 'pickmethod', 'auto', ...
      @(value) validateChoice(value, {'auto'}, 'UnsupportedOption'));
   addParameter(parser, 'weights', ones(size(y)), @validateWeights);
   addParameter(parser, 'useax', 'none', ...
      @(value) validateChoice(value, {'none'}, 'UnsupportedOption'));
   addParameter(parser, 'refpoints', NaN, @validateReference);
   parse(parser, x, y, varargin{:});
   modeltype = lower(char(parser.Results.modeltype));

   % Normalize orientation without inferring grids or multiple responses.
   x = validatePredictors(x, modeltype);
   if ~isvector(y) || numel(y) ~= size(x, 1)
      error('modelfit:InvalidShape', ...
         'y must be a vector with one response per predictor row.');
   end
   y = double(y(:));
   weights = parser.Results.weights;
   if ~isscalar(weights) && numel(weights) ~= numel(y)
      error('modelfit:InvalidWeights', 'Unit weights must match y.');
   end

   % Each written model keeps its original fitting coordinates.
   [F, A] = setupModel(x, modeltype);
   if isempty(A)
      [coefs, objective] = fitTransformed(x, y, modeltype);
   else
      validateDesign(A);
      coefs = A\y;
      objective = struct('scale', 'identity', ...
         'SSE', sum((y - A*coefs).^2));
   end
   validateResult(coefs);
   predict = @(newx) predictValues(newx, modeltype, F, coefs);
   yhat = predict(x);

   % Original-response statistics remain separate from transformed loss.
   residuals = y - yhat;
   SSE = sum(residuals.^2);
   SST = sum((y - mean(y)).^2);
   validateResult([SSE; SST; objective.SSE]);
   R2 = NaN;
   if SST ~= 0
      R2 = 1 - SSE/SST;
      validateResult(R2);
   end
   Fit = struct('modeltype', modeltype, 'fitmethod', 'ols', ...
      'coefs', coefs(:), 'yhat', yhat, 'residuals', residuals, ...
      'stats', struct('SSE', SSE, 'SST', SST, 'R2', R2), ...
      'objective', objective, 'weights', ones(size(y)), 'predict', predict);
end

function valid = validateFiniteData(value)
   %VALIDATEFINITEDATA Reject data that cannot enter a real finite fit.
   if ~isnumeric(value) || ~ismatrix(value) || isempty(value) ...
         || ~isreal(value) || any(~isfinite(value(:)))
      error('modelfit:InvalidData', 'Data must be nonempty, real and finite.');
   end
   valid = true;
end

function valid = validateChoice(value, choices, identifier)
   %VALIDATECHOICE Accept only implemented text options.
   if ~(ischar(value) && isrow(value)) ...
         && ~(isstring(value) && isscalar(value) && ~ismissing(value))
      error('modelfit:InvalidOption', 'Options must be scalar text.');
   end
   if ~any(strcmpi(value, choices))
      error(['modelfit:' identifier], 'The requested option is unsupported.');
   end
   valid = true;
end

function valid = validateWeights(value)
   %VALIDATEWEIGHTS Preserve the written unit-weight objectives.
   if ~isnumeric(value) || ~isreal(value) || ~isvector(value) ...
         || isempty(value) || any(~isfinite(value(:)))
      error('modelfit:InvalidWeights', 'Weights must be a finite real vector.');
   end
   if any(value(:) ~= 1)
      error('modelfit:UnsupportedWeights', 'Only unit weights are supported.');
   end
   valid = true;
end

function valid = validateReference(value)
   %VALIDATEREFERENCE Keep reference-point fits explicitly unsupported.
   if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isnan(value)
      error('modelfit:UnsupportedOption', 'refpoints must be scalar NaN.');
   end
   valid = true;
end

function x = validatePredictors(x, modeltype)
   %VALIDATEPREDICTORS Apply the same shape and domain rules to new inputs.
   validateFiniteData(x);
   if ismember(modeltype, {'plane', 'general2nd', 'right'})
      if size(x, 2) ~= 2
         error('modelfit:InvalidShape', 'This model requires N-by-2 x.');
      end
   else
      if ~isvector(x)
         error('modelfit:InvalidShape', 'This model requires a vector x.');
      end
      x = x(:);
   end
   x = double(x);
   if (strcmp(modeltype, 'power') && any(x <= 0)) ...
         || (strcmp(modeltype, 'satgrowth') && any(x == 0))
      error('modelfit:TransformDomain', ...
         'Predictors lie outside the selected transform domain.');
   end
end

function [F, A] = setupModel(x, modeltype)
   %SETUPMODEL Place each model term directly above its design column.
   % Polynomial fits use integer powers of the independent variable.
   % The two-predictor models take their columns from the supplied matrix.
   A = [];
   if ismember(modeltype, {'plane', 'general2nd', 'right'})
      x1v = x(:, 1);
      x2v = x(:, 2);
   end
   switch modeltype
      case 'linear'
         F = @(b, x) b(1)*x.^1 + b(2)*x.^0;
         A =             [x.^1        x.^0];
      case 'quadratic'
         F = @(b, x) b(1)*x.^2 + b(2)*x.^1 + b(3)*x.^0;
         A =             [x.^2        x.^1        x.^0];
      case 'originline'
         F = @(b, x) b(1)*x.^1;
         A =              x.^1;
      case 'trig'
         F = @(b, x) b(1)*cos(x) + b(2)*sin(x);
         A =             [cos(x)        sin(x)];
      case 'trigoffset'
         F = @(b, x) b(1)*cos(x) + b(2)*sin(x) + b(3)*x.^0;
         A =             [cos(x)        sin(x)        x.^0];
      case 'plane'
         F = @(b, x1e, x2e) b(1)*x1e.^1 + b(2)*x2e.^1 + b(3)*x2e.^0;
         A =                    [x1v.^1        x2v.^1        x2v.^0];
      case 'general2nd'
         F = @(c, x1e, x2e) c(1)*x1e.^2 + c(2)*x1e.*x2e + c(3)*x2e.^2 + c(4)*x1e + c(5)*x2e + c(6)*x1e.^0;
         A =                    [x1v.^2        x1v.*x2v        x2v.^2        x1v        x2v        x1v.^0];
      case 'right'
         F = @(c, x1e, x2e) c(1)*x1e.^2 + c(2)*x1e.*x2e + c(3)*x2e.^2 + c(4)*x1e + c(5)*x2e + c(6)*x1e.^0 + c(7)*cos(2*pi*x1e);
         A =                    [x1v.^2        x1v.*x2v        x2v.^2        x1v        x2v        x1v.^0        cos(2*pi*x1v)];
      case 'exponential'
         F = @(b, x) b(1).*exp(b(2).*x);
      case 'power'
         F = @(b, x) b(1).*x.^b(2);
      case 'satgrowth'
         F = @(b, x) b(1).*x./(b(2)+x);
   end
end

function validateDesign(A)
   %VALIDATEDESIGN Require identifiable coefficients before solving.
   validateResult(A);
   if size(A, 1) < size(A, 2) || rank(A) < size(A, 2)
      error('modelfit:RankDeficient', ...
         'The model requires enough independent observations.');
   end
end

function [coefs, objective] = fitTransformed(x, y, modeltype)
   %FITTRANSFORMED Preserve the three written degree-one regressions.
   if (ismember(modeltype, {'exponential', 'power'}) && any(y <= 0)) ...
         || (strcmp(modeltype, 'satgrowth') && any(y == 0))
      error('modelfit:TransformDomain', ...
         'Responses lie outside the selected transform domain.');
   end
   switch modeltype
      case 'exponential'
         xi = x;
         eta = log(y);
         scale = 'log';
      case 'power'
         xi = log10(x);
         eta = log10(y);
         scale = 'log10';
      case 'satgrowth'
         xi = 1./x;
         eta = 1./y;
         scale = 'reciprocal';
   end
   validateResult(eta);
   validateDesign([xi ones(size(xi))]);
   P = polyfit(xi, eta, 1);

   % Convert fitted coefficients without changing the minimized residuals.
   switch modeltype
      case 'exponential'
         coefs = [exp(P(2)); P(1)];
      case 'power'
         coefs = [10^P(2); P(1)];
      case 'satgrowth'
         if P(2) == 0
            error('modelfit:SingularSaturation', ...
               'The reciprocal intercept is zero.');
         end
         coefs = [1/P(2); P(1)/P(2)];
   end
   % A zero back-transformed amplitude cannot represent positive responses.
   if ~strcmp(modeltype, 'satgrowth') && coefs(1) == 0
      error('modelfit:NonfiniteResult', ...
         'The back-transformed amplitude underflows to zero.');
   end
   objective = struct('scale', scale, 'SSE', sum((eta - polyval(P, xi)).^2));
end

function yhat = predictValues(x, modeltype, F, coefs)
   %PREDICTVALUES Evaluate the fitted model on explicitly supplied inputs.
   x = validatePredictors(x, modeltype);
   if strcmp(modeltype, 'satgrowth') ...
         && any(coefs(2) + x == 0)
      error('modelfit:SingularSaturation', ...
         'A prediction denominator is zero.');
   end
   if ismember(modeltype, {'plane', 'general2nd', 'right'})
      yhat = F(coefs, x(:, 1), x(:, 2));
   else
      yhat = F(coefs, x);
   end
   validateResult(yhat);
   yhat = yhat(:);
end

function validateResult(value)
   %VALIDATERESULT Fail rather than return overflow or complex estimates.
   if ~isreal(value) || any(~isfinite(value(:)))
      error('modelfit:NonfiniteResult', ...
         'The selected model produces a nonfinite or complex result.');
   end
end

% Deferred teaching fragment: original-response nonlinear fitting.
% This objective differs from the three transformed regressions above.
% It needs a separate estimator decision and an initial-coefficient policy.
% The unfinished scaffold's nonLinearFitter always raised an error.
% Chapra, second edition, Section 14.5 supplies the fSSR pattern:
%    fSSR = @(b, x, y) sum(( y - F(b, x) ).^2);
%    [coefs, Sr] = fminsearch(@(dum) fSSR(dum, x, y), b0);
