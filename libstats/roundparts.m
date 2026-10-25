function rounded_parts = roundparts(parts, method, kwargs)
   %ROUNDPARTS Rounds parts to ensure they sum to 100% using various methods.
   %
   %    rounded_parts = ROUNDPARTS(parts)
   %    rounded_parts = ROUNDPARTS(parts, method)
   %    rounded_parts = ROUNDPARTS(parts, method, binedges=binedges)
   %    rounded_parts = ROUNDPARTS(parts, method, sum=total)
   %
   %  Description:
   %
   %    ROUNDED_PARTS = ROUNDPARTS(PARTS) takes a vector of parts (percentages)
   %    and rounds them such that the sum of the rounded values is 100%.
   %
   %    ROUNDED_PARTS = ROUNDPARTS(PARTS, METHOD) applies the specified rounding
   %    method. Available methods include:
   %       - 'Hamilton': Largest Remainder Method (default)
   %       - 'Jefferson': D'Hondt Method
   %       - 'Webster': Sainte-Laguë Method
   %       - 'Adams': Smallest Remainder Method
   %
   %    Background on Methods:
   %       - **Hamilton's Method** (Largest Remainder or Hare Quota): This
   %         method first rounds down the parts and then distributes the
   %         remaining percentage points to the parts with the largest
   %         remainders. It is commonly used in proportional representation
   %         voting systems.
   %
   %       - **Jefferson's Method** (D'Hondt Method): This is a highest averages
   %         method that divides each part by a sequence of divisors
   %         (1,2,3,...). The parts with the largest resulting quotients are
   %         assigned the additional percentage points. It tends to favor larger
   %         parts and is also used in electoral systems.
   %
   %       - **Webster's Method** (Sainte-Laguë Method): Another highest
   %         averages method, but it uses divisors of 1, 3, 5, etc., which
   %         provides a more balanced approach compared to Jefferson's method.
   %         It is also used in proportional representation but gives smaller
   %         parts a better chance to receive additional percentage points.
   %
   %       - **Adams's Method** (Smallest Remainder Method): This method rounds
   %         up the parts first and then removes the excess from the parts with
   %         the smallest remainders. It is less common and tends to favor
   %         smaller parts.
   %
   %    ROUNDED_PARTS = ROUNDPARTS(_, BINEDGES=BINEDGES) allows for binning
   %    of the parts before rounding. The 'binedges' should be a vector
   %    specifying the edges of the bins. The function will sum the parts within
   %    each bin, apply the selected method to those sums, and distribute each
   %    bin's rounded total proportionally among its members. Ordinary rounding
   %    is retained when the members sum to that bin total. Otherwise, their
   %    quotas are rounded down and the remaining units go to the largest
   %    fractional remainders; exact ties retain the original member order.
   %    This preserves each feasible bin total. Empty or zero-weight bins remain
   %    zero when their award is zero. A nonzero award for such a bin raises
   %    roundparts:InfeasibleBinAward because no proportional allocation exists.
   %
   %    ROUNDED_PARTS = ROUNDPARTS(_, SUM=TOTAL) sets the target sum to TOTAL.
   %    Supply parts that sum to TOTAL before rounding. The default is 100.
   %
   %  Inputs:
   %
   %    parts    - A vector of values that sum to the target before rounding.
   %    method   - (Optional) A string specifying the rounding method.
   %    binedges - (Optional) A vector specifying bin edges.
   %    sum      - (Optional) Target sum for rounding (default 100).
   %
   %  Outputs:
   %
   %    rounded_parts - Rounded values preserving feasible bin totals.
   %
   %  Example:
   %
   %    parts = [30.2, 20.8, 49.0];
   %    rounded_parts = roundparts(parts);
   %
   %    parts = [10.1, 20.2, 30.3, 39.4];
   %    binedges = [0, 30, 40];
   %    rounded_parts = roundparts(parts, 'Jefferson', 'binedges', binedges);
   %
   % See also:

   arguments
      parts (:, 1) double {mustBeNonempty}
      method (1, :) char {...
         mustBeMember(method, {'Hamilton', 'Jefferson', 'Webster', 'Adams'})} ...
         = 'Hamilton'
      kwargs.sum (1, 1) double = 100
      kwargs.binedges (:, 1) double = []
   end
   binedges = kwargs.binedges;

   % Handle binning if binedges are provided
   if ~isempty(binedges)
      [~, ~, bins] = histcounts(parts, binedges);
      binned_parts = accumarray(bins(:), parts(:));
      binned_parts = roundparts(binned_parts, method, "sum", kwargs.sum);

      % Distribute rounded bin values back to individual parts
      rounded_parts = zeros(size(parts));
      for n = 1:numel(binned_parts)
         in = bins == n;
         binned_sum = sum(parts(in));
         if binned_sum > 0
            quotas = (parts(in) / binned_sum) * binned_parts(n);
            rounded_bin = round(quotas);

            % Correct only bins whose rounded members miss their award.
            if sum(rounded_bin) ~= binned_parts(n)
               rounded_bin = hamilton_method(quotas, binned_parts(n));
            end
            rounded_parts(in) = rounded_bin;
         elseif binned_sum == 0 && binned_parts(n) ~= 0
            % Zero total weight cannot distribute a nonzero selected award.
            error('roundparts:InfeasibleBinAward', ...
               ['Cannot distribute award %g for bin %d ' ...
               'with zero total weight.'], binned_parts(n), n);
         end
      end
      return
   end

   switch lower(method)
      case 'hamilton'
         rounded_parts = hamilton_method(parts, kwargs.sum);
      case 'jefferson'
         rounded_parts = jefferson_method(parts, kwargs.sum);
      case 'webster'
         rounded_parts = webster_method(parts, kwargs.sum);
      case 'adams'
         rounded_parts = adams_method(parts, kwargs.sum);
   end
end

function rounded_parts = hamilton_method(parts, total)
   % Initial rounding down
   integers = floor(parts);
   remainders = parts - integers;

   % Calculate how much is left to reach the requested total
   deficit = total - sum(integers);

   % Sort indices by remainder (largest to smallest)
   [~, indices] = sort(remainders, 'descend');

   % Distribute the deficit
   rounded_parts = integers;
   rounded_parts(indices(1:deficit)) = rounded_parts(indices(1:deficit)) + 1;
end

function rounded_parts = jefferson_method(parts, total)
   % Implement Jefferson's (D'Hondt) method
   divisors = 1:total;
   quotients = parts ./ divisors;
   [~, idx] = sort(quotients(:), 'descend');
   idx = mod(idx(1:total) - 1, numel(parts)) + 1;
   rounded_parts = accumarray(idx, 1, [numel(parts), 1]);
end

function rounded_parts = webster_method(parts, total)
   % Implement Webster's (Sainte-Laguë) method
   divisors = 2*(0:(total-1)) + 1;
   quotients = parts ./ divisors;
   [~, idx] = sort(quotients(:), 'descend');
   idx = mod(idx(1:total) - 1, numel(parts)) + 1;
   rounded_parts = accumarray(idx, 1, [numel(parts), 1]);
end

function rounded_parts = adams_method(parts, total)
   % Initial rounding up
   ceiling_parts = ceil(parts);
   remainders = ceiling_parts - parts;

   % Calculate how much needs to be removed to reach the requested total
   surplus = sum(ceiling_parts) - total;

   % Sort indices by remainder (smallest to largest)
   [~, indices] = sort(remainders, 'ascend');

   % Distribute the surplus
   rounded_parts = ceiling_parts;
   rounded_parts(indices(1:surplus)) = rounded_parts(indices(1:surplus)) - 1;
end
