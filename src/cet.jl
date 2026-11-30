# Shared CET validation and expressions. Public blocks supply their own variable
# layouts and parameters; finite and linear transformations use the same rules.

function _validate_cet_parameters(exponent, scale, shares; context::String)
    exponent isa Real && isfinite(exponent) && exponent >= 1 ||
        throw(ArgumentError("$(context): the CET power exponent must be finite and at least 1. " *
            "Use 1 + 1/elasticity for finite positive transformation elasticity, " *
            "or 1 for infinite elasticity (perfect transformation)."))
    scale isa Real && isfinite(scale) && scale > 0 ||
        throw(ArgumentError("$(context): the CET scale must be finite and positive."))
    !isempty(shares) && all(share -> share isa Real && isfinite(share) && share > 0, shares) ||
        throw(ArgumentError("$(context): shares of the declared CET outputs must be finite and positive."))
    return isone(exponent)
end

function _cet_quantity_expr(output, scale, shares, quantities, exponent; linear::Bool)
    terms = EAdd([
        EMul([share, linear ? quantity : EPow(quantity, exponent)])
        for (share, quantity) in zip(shares, quantities)
    ])
    aggregate = linear ? terms : EPow(terms, EDiv(EConst(1.0), exponent))
    return EEq(output, EMul([scale, aggregate]))
end

function _cet_allocation_expr(quantity, output, sale_price, output_price,
    scale, share, exponent; linear::Bool)
    if linear
        # Equal marginal revenues for the declared active output destinations.
        # The remaining model equations determine their quantities.
        return EEq(EMul([scale, share, output_price]), sale_price)
    end
    ratio = EDiv(
        EMul([EPow(scale, exponent), share, output_price]),
        sale_price,
    )
    return EEq(quantity, EMul([
        EPow(ratio, EDiv(EConst(1.0), EAdd([EConst(1.0), ENeg(exponent)]))),
        output,
    ]))
end

function _cet_relative_allocation_expr(first_quantity, second_quantity,
    first_price, second_price, first_share, second_share, exponent; linear::Bool)
    if linear
        return EEq(EMul([second_price, first_share]), EMul([first_price, second_share]))
    end
    ratio = EDiv(EMul([first_price, second_share]), EMul([second_price, first_share]))
    return EEq(EDiv(first_quantity, second_quantity), EPow(ratio,
        EDiv(EConst(1.0), EAdd([exponent, ENeg(EConst(1.0))]))))
end
