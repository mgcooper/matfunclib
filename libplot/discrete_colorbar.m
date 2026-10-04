function [c, cmap, I] = discrete_colorbar(varargin)
   %DISCRETE_COLORBAR Create a discrete colorbar and optional value indices.
   %
   % Syntax
   %   [c, cmap] = discrete_colorbar(data, Name, Value)
   %   [c, cmap, I] = discrete_colorbar(data, 'Levels', levels)
   %   [c, cmap, I] = discrete_colorbar(data, 'BinEdges', edges)
   %
   % Description
   %   Levels assigns one color to each listed value. BinEdges assigns colors
   %   to intervals [left, right), including the final right edge. Both modes
   %   set indexed color limits and labels from the supplied definition.
   %   Nonfinite data receive index zero so callers can draw missing values
   %   separately. The helper changes only the selected axes.
   %
   % Inputs
   %   data      - Numeric data. The default NaN keeps the legacy no-data form.
   %   Axes      - Target axes. The default is the current axes.
   %   Levels    - Strictly increasing finite values, exclusive of BinEdges.
   %               Empty Levels requires entirely nonfinite data.
   %   BinEdges  - At least two strictly increasing finite interval edges.
   %   nvals     - Legacy colormap size; default 10. The legacy no-data form
   %               retains ten colors regardless of nvals.
   %   location  - Colorbar location; default 'eastoutside'.
   %   setticks  - Set rounded legacy bin-center labels; default false.
   %               Explicit Levels and BinEdges always set their own labels.
   %
   % Outputs
   %   c         - Colorbar for the selected axes.
   %   cmap      - One RGB row per level or bin. Empty Levels uses neutral gray.
   %   I         - Indices with the same shape as data, or [] in legacy mode.
   %               Finite values outside the definition raise an error.
   %
   % See also: colorbar, colormap, discretize, getnumprecision

   % parse inputs
   [data, nvals, location, setticks, ax, levels, edges, mode] = ...
      parseinputs(mfilename, varargin{:});

   % Resolve colors and labels before graphics so invalid definitions do not
   % alter an existing axes or create a partial colorbar.
   if isnan(nvals)
      nvals = 10;
   end
   I = [];
   ticks = [];
   labels = {};
   noData = isempty(data) || all(isnan(data(:)));

   if strcmp(mode, 'levels')
      % Exact levels keep distinct quantities visible on a shared scale.
      [present, I] = ismember(data, levels);
      if any(~present(isfinite(data)))
         error('discrete_colorbar:outsideDefinition', ...
            'Every finite data value must occur in Levels.');
      end
      I(~isfinite(data)) = 0;
      nvals = numel(levels);
      ticks = 1:nvals;
      % Scalar JSON keeps decimal labels short without merging nearby values.
      labels = arrayfun(@jsonencode, levels(:), 'UniformOutput', false);
      if isempty(levels)
         cmap = [0.88 0.88 0.88];
      else
         cmap = parula(nvals);
      end

   elseif strcmp(mode, 'edges')
      % MATLAB's final-edge rule includes the maximum in the final bin.
      I = discretize(data, edges);
      if any(isnan(I(isfinite(data))))
         error('discrete_colorbar:outsideDefinition', ...
            'Every finite data value must lie within BinEdges.');
      end
      I(~isfinite(data)) = 0;
      nvals = numel(edges) - 1;
      cmap = parula(nvals);
      ticks = 1:nvals;
      edgeLabels = string(arrayfun(@jsonencode, edges, 'UniformOutput', false));
      labels = "[" + edgeLabels(1:end-1) + ", " + edgeLabels(2:end) + ")";
      labels(end) = "[" + edgeLabels(end-1) + ", " + edgeLabels(end) + "]";
      labels = cellstr(labels(:));

   elseif noData
      % if no data or nvals are passed in, use default labels
      cmap = parula(10);

   else
      % otherwise set the colormap to nvals
      cmap = parula(nvals);
      if setticks
         % Build the tick marks and labels.
         finiteData = data(isfinite(data));
         if isempty(finiteData)
            ticks = [];
         elseif min(finiteData) == max(finiteData)
            ticks = finiteData(1);
         else
            minval = min(finiteData);
            maxval = max(finiteData);
            newticks = linspace(minval, maxval, nvals+1);
            halftick = diff(newticks(1:2))/2;
            newticks = newticks + halftick;
            newticks = newticks(1:end-1);

            % Round tick labels to the inferred precision.
            % Zero has no logarithmic precision; keep it at zero. Remove
            % repeated rounded ticks because ColorBar requires increasing ones.
            prec = getnumprecision(abs(newticks));
            prec(~isfinite(prec)) = 0;
            for n = 1:numel(newticks)
               newticks(n) = round(newticks(n), prec(n));
            end
            ticks = unique(newticks);
         end
         labels = cellstr(num2str(ticks(:)));
      end
   end

   % make the colorbar
   % Target each graphics call so another axes retains its own color scale.
   if isempty(ax)
      ax = gca;
   end
   c = colorbar(ax, 'Location', location);
   colormap(ax, cmap);
   if ~strcmp(mode, 'legacy')
      clim(ax, [0.5, size(cmap, 1)+0.5]);
   end

   % Apply the colorbar settings.
   if ~strcmp(mode, 'legacy') || (setticks && ~noData)
      c.Ticks = ticks;
      c.TickLabels = labels;
   end
   if ~strcmp(mode, 'legacy') || ~noData
      c.TickLength = 0.0;
   end
end

% parse inputs
function [data, nvals, location, setticks, ax, levels, edges, mode] = ...
      parseinputs(funcname, varargin)
   %PARSEINPUTS Validate one color definition before changing graphics.

   % Retain legacy names while making the explicit definitions independent
   % of legacy color counts and rounded tick options.
   p = inputParser;
   p.FunctionName = funcname;
   p.addOptional( 'data', nan, @isnumeric);
   p.addParameter('nvals', nan, @isnumeric);
   p.addParameter('location', 'eastoutside', @ischar);
   p.addParameter('setticks', false, @islogical);
   p.addParameter('Axes', []);
   p.addParameter('Levels', []);
   p.addParameter('BinEdges', []);
   p.parse(varargin{:});

   % Keep data shape intact for the returned indices.
   data = p.Results.data;
   nvals = p.Results.nvals;
   location = p.Results.location;
   setticks = p.Results.setticks;
   ax = p.Results.Axes;
   levels = p.Results.Levels;
   edges = p.Results.BinEdges;
   mode = 'legacy';
   hasLevels = ~ismember('Levels', p.UsingDefaults);
   hasEdges = ~ismember('BinEdges', p.UsingDefaults);

   % Definition errors must not change an unrelated current axes.
   if ~isreal(data)
      error('discrete_colorbar:invalidData', 'Data must be real numeric values.');
   end
   if ~isempty(ax) && ~(isscalar(ax) && isgraphics(ax, 'axes'))
      error('discrete_colorbar:invalidAxes', 'Axes must be an axes handle.');
   end
   if ~isscalar(nvals) || ~isreal(nvals) || ...
         ~(isnan(nvals) || (isfinite(nvals) && nvals > 0 && nvals == fix(nvals)))
      error('discrete_colorbar:invalidCount', 'nvals must be a positive integer.');
   end
   if ~isscalar(setticks)
      error('discrete_colorbar:invalidTicks', 'setticks must be a logical scalar.');
   end
   if hasLevels && hasEdges
      error('discrete_colorbar:definitionConflict', ...
         'Specify Levels or BinEdges, not both.');
   elseif hasLevels
      mode = 'levels';
      if ~isnumeric(levels) || ~isreal(levels) || ...
            (~isvector(levels) && ~isempty(levels)) || ...
            any(~isfinite(levels(:))) || any(diff(levels(:)) <= 0)
         error('discrete_colorbar:invalidLevels', ...
            'Levels must contain strictly increasing finite values.');
      end
   elseif hasEdges
      mode = 'edges';
      if ~isnumeric(edges) || ~isreal(edges) || ~isvector(edges) || ...
            numel(edges) < 2 || any(~isfinite(edges(:))) || ...
            any(diff(edges(:)) <= 0)
         error('discrete_colorbar:invalidEdges', ...
            'BinEdges must contain at least two increasing finite values.');
      end
      edges = edges(:);
   end
end
% former syntax is saved at the end (in case this breaks antyhing)

% % I think the key is adjusting c.Limits
%
% % otherwise, try to determine even tick marks and/or adjust nvals
%
% minmaxvals = [10^(floor(log10(minval))) 10^(ceil(log10(maxval)))];
% newticks = floor(linspace(minmaxvals(1),minmaxvals(2),nvals));
%
% c.Limits = minmaxvals;
% c.Ticks =

% % not sure if its worth the time to figure out how to get the best tick
% % marks for a log plot and then adjust the tickmarks
% % modify the colorbar
% if strcmp(flog,'log') == true
%    set(gca,'ColorScale','log');
% end
%
% if strcmp(flog,'log') == true
%    cticklabels = c.TickLabels;
%    %newcticklabels = cticklabels(1:5:end);
%    %tickinds = 1:5:length(cticklabels);
%    tickinds = 1:length(cticklabels);
%    for n = 1:length(cticklabels)
%       if any(n == tickinds)
%          cticknum = str2double(cticklabels{n});
%          cticklabel = exp(cticknum);
%
%          exp(floor(exp(cticknum)))
%
%          if cticknum
%
%             cticklabel = roundn(exp(str2num(cticklabels{n})),0);
%             %cticklabel = roundn(10^str2num(cticklabels{n}),0);
%             c.TickLabels{n} = cticklabel;
%          else
%             c.TickLabels{n} = '';
%          end
%       end
%
%       else
%          c.TickLabels = {num2str(newticks(:))};
%    end
%
% end
%
%
%



% % former syntax (in case this breaks antyhing)
% % function [c,cmap] = discrete_colorbar(data,nvals,location,varargin)
% % narginchk(3,4)
%
% % first make the colorbar
% c = colorbar(location);
%
% % % % % % % % % % % % % % % % % % % % % % % % % % % % % % % % %
% % NOTE: need to fix the nargin, what I want is to be able to pass in a
% % colormap e.g. 'parula' and maybe the ticklabels, but i also want to
% % be able to set 'log'
%
% % % if 3 args are given, make the ticklabels from nvals
% if nargin == 3
%    cmap = colormap(parula(nvals));
%    ticklabels = {num2str((1:nvals)')};
% elseif nargin == 4
%    cmap = colormap(parula(nvals));
%    ticklabels = {num2str((1:nvals)')};
%    flog = varargin{1};
% elseif nargin == 5
%    % if 5 args are given, assume the fourth one is the name of a colormap,
%    % and I guess the second one is custom tick labels
%    cmap = colormap(varargin{1}(nvals));
%    ticklabels = varargin{2};
% end
