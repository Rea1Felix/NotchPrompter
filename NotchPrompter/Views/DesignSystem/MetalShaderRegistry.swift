//
//  MetalShaderRegistry.swift
//  NotchPrompter
//
//  Single-source Metal ShaderLibrary cache loading default.metallib once from Bundle.main.
//

import SwiftUI

enum MetalShaderRegistry {
    private static let cachedLibrary: ShaderLibrary? = {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "metallib") else {
            return nil
        }
        return ShaderLibrary(url: url)
    }()

    static let prismaticUnder: ShaderFunction? = {
        cachedLibrary?.prismaticGlowUnder
    }()

    static let prismaticOver: ShaderFunction? = {
        cachedLibrary?.prismaticGlowOver
    }()

    static let prismaticUnified: ShaderFunction? = {
        cachedLibrary?.prismaticGlowUnified
    }()

    static let liquidGlassThumb: ShaderFunction? = {
        cachedLibrary?.liquidGlassThumb
    }()
}
