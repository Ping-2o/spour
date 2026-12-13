// Signing: reading a certificate and its profile, and what can be said about an app before it is
// signed. The strings and the class list of Chroma's updater (SigningIdentity, SigningMaterial,
// BundleSigner, CertificateInfo, ProvisioningProfile, ASN1) are what this follows.
//
// The certificate is a .p12 (SecPKCS12Import) and the profile is a .mobileprovision, whose CMS
// wrapper this reads by taking the plist out of it. Signing the Mach-O itself is a device job: it
// needs the private key through the keychain and a CMS signature, and the binary's own evidence
// stops at the checks below (64-bit, decrypted, room for a signature), which is what
// SGBundleSigner does here.
#import <Foundation/Foundation.h>
#import <Security/Security.h>

extern NSErrorDomain const SGSigningErrorDomain;

// A DER reader, enough for the certificate and profile fields the updater names.
@interface SGASN1 : NSObject
// Reads one TLV at `offset`: its tag, the contents and where the next one starts. NO on a short read.
+ (BOOL)readAt:(NSUInteger *)offset inData:(NSData *)data tag:(uint8_t *)tag contents:(NSRange *)contents;
@end

@interface SGCertificateInfo : NSObject
@property (nonatomic, copy) NSString *name;           // the subject summary
@property (nonatomic, copy) NSString *teamIdentifier;
@property (nonatomic, copy) NSString *serialNumber;
@property (nonatomic, strong) NSDate *expiration;
@property (nonatomic, readonly) BOOL expired;
+ (instancetype)infoWithCertificate:(SecCertificateRef)certificate;
@end

@interface SGProvisioningProfile : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *appIDName;
@property (nonatomic, copy) NSString *UUID;
@property (nonatomic, copy) NSArray<NSString *> *teamIdentifiers;
@property (nonatomic, copy) NSArray<NSString *> *provisionedDevices;
@property (nonatomic, copy) NSDictionary *entitlements;
@property (nonatomic, copy) NSArray<NSData *> *developerCertificates;
@property (nonatomic, strong) NSDate *expiration;
@property (nonatomic, readonly) BOOL expired;
@property (nonatomic, readonly) BOOL hasProvisionedDevices;
+ (instancetype)profileWithData:(NSData *)data;   // nil when it is not a profile
@end

@interface SGSigningIdentity : NSObject
@property (nonatomic, readonly) SecIdentityRef identity;
@property (nonatomic, readonly) SecCertificateRef certificate;
@property (nonatomic, strong) SGCertificateInfo *info;
+ (instancetype)identityWithIdentity:(SecIdentityRef)identity;
@end

// A certificate, its password and the profile that goes with it.
@interface SGSigningMaterial : NSObject
@property (nonatomic, strong) SGSigningIdentity *identity;
@property (nonatomic, strong) SGProvisioningProfile *profile;
@property (nonatomic, copy) NSString *password;
+ (instancetype)materialWithP12:(NSData *)p12
                       password:(NSString *)password
                        profile:(NSData *)profile
                          error:(NSError **)error;
@end

typedef NS_ENUM(NSInteger, SGBundleSignerError) {
    SGBundleSignerErrorNotMachO = 1,
    SGBundleSignerErrorNot64Bit,
    SGBundleSignerErrorEncrypted,
    SGBundleSignerErrorNoRoom,
    SGBundleSignerErrorNeedsDevice,   // the signature itself is written by the device's keychain
};

// The checks the updater can make off the device. `signBinaryAtURL:` is the device step and answers
// SGBundleSignerErrorNeedsDevice after the checks pass.
@interface SGBundleSigner : NSObject
@property (nonatomic, strong) SGSigningMaterial *material;
- (BOOL)signBinaryAtURL:(NSURL *)url bundleIdentifier:(NSString *)bundleIdentifier error:(NSError **)error;
+ (BOOL)isMachO64:(NSData *)binary;
+ (BOOL)isDecrypted:(NSData *)binary;
+ (BOOL)hasSignatureRoom:(NSData *)binary;
@end
